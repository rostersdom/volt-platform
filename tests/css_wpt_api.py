"""Run pinned, synchronous CSS API testharness tests in a diagnostic worker."""
from hashlib import sha256
from html.parser import HTMLParser
import json
import os
from pathlib import Path
import shlex
import subprocess

from css_wpt import ROOT


FIXTURES = ROOT / "tests" / "fixtures"
API_PREFIXES = ("css/css-conditional/js/CSS-supports-", "css/mediaqueries/")
UPSTREAM = ("/resources/testharness.js", "/resources/testharnessreport.js")
MEDIA_HELPER = "resources/matchmedia-utils.js"
# QuickJS-NG v0.18.0 official amalgam, shared with the browser's modern worker.
QUICKJS_SHA256 = {
    "quickjs.h": "6d3879c856551653a1c64fabe52d6d07dc84e97bac3df45848df626702fc30de",
    "quickjs-amalgam.c": "c58c7ee45ac100e89add606aa5a35ddd7648d8252835c5389b9439c9c9fcfc24",
}


class ApiUnavailable(Exception):
    pass


class HarnessMarkup(HTMLParser):
    def __init__(self, resources):
        super().__init__()
        self.resources = resources
        self.scripts = []
        self.current = None

    def handle_starttag(self, tag, attrs):
        if tag not in ("html", "head", "meta", "title", "link", "body", "script"):
            raise ApiUnavailable("requires a document DOM")
        if any(name.startswith("on") for name, _ in attrs):
            raise ApiUnavailable("requires a document event lifecycle")
        attributes = dict(attrs)
        if ((tag == "meta" and "http-equiv" in attributes) or
                (tag == "link" and "stylesheet" in (attributes.get("rel") or "").lower().split())):
            raise ApiUnavailable("requires document metadata or stylesheet loading")
        if tag != "script":
            return
        mime = (attributes.get("type") or "").strip().lower()
        url = attributes.get("src")
        if (any(name not in ("src", "type") for name in attributes) or
                mime not in ("", "text/javascript", "application/javascript") or
                ("src" in attributes and url not in (*UPSTREAM, *self.resources))):
            raise ApiUnavailable("requires a script type or resource outside this adapter")
        self.current = (url, [])

    def handle_startendtag(self, tag, attrs):
        if tag == "script":
            raise ApiUnavailable("requires explicit HTML script end tags")
        self.handle_starttag(tag, attrs)

    def handle_data(self, data):
        if self.current is not None:
            self.current[1].append(data)

    def handle_endtag(self, tag):
        if tag == "script" and self.current is not None:
            url, parts = self.current
            self.scripts.append((url, "".join(parts)))
            self.current = None


def harness_scripts(markup, resources=()):
    parser = HarnessMarkup(resources)
    parser.feed(markup)
    parser.close()
    if parser.current is not None or len(parser.scripts) < 3:
        raise ApiUnavailable("requires complete upstream harness and test scripts")
    if tuple(url for url, _ in parser.scripts[:2]) != UPSTREAM or any(url in UPSTREAM for url, _ in parser.scripts[2:]):
        raise ApiUnavailable("requires the upstream harness before test scripts")
    if any(code.strip() for url, code in parser.scripts if url is not None):
        raise ApiUnavailable("requires external harness scripts without alternate inline bodies")
    return [(url, code) for url, code in parser.scripts[2:] if url or code]


def parse_harness_result(text):
    try:
        result = json.loads(text)
        if not isinstance(result, list) or len(result) != 3:
            raise ValueError("invalid harness result")
        status, message, subtests = result
        if (type(status) is not int or not 0 <= status <= 3 or
                not (message is None or isinstance(message, str)) or not isinstance(subtests, list)):
            raise ValueError("incomplete harness result")
        for result in subtests:
            if not isinstance(result, list) or len(result) != 3:
                raise ValueError("invalid subtest result")
            name, outcome, detail = result
            if (not isinstance(name, str) or type(outcome) is not int or not 0 <= outcome <= 4 or
                    not (detail is None or isinstance(detail, str))):
                raise ValueError("invalid subtest result")
    except (ValueError, TypeError):
        return "ERROR", "missing or invalid upstream testharness result", {}
    details = {"harness_status": status, "harness_message": message, "subtests": subtests}
    if status != 0:
        return "ERROR", message or f"testharness status {status}", details
    if not subtests:
        return "ERROR", "testharness reported no subtests", details
    failures = sum(outcome != 0 for _, outcome, _ in subtests)
    if failures:
        return "FAIL", f"{failures}/{len(subtests)} testharness subtests did not pass", details
    return "ASSERTIONS_OK", "", details


def build_api_worker(directory, quickjs):
    for name, digest in QUICKJS_SHA256.items():
        path = quickjs / name
        if not path.is_file() or sha256(path.read_bytes()).hexdigest() != digest:
            raise ValueError(f"--quickjs-dir must contain {name} from QuickJS-NG v0.18.0's release amalgam")
    source = quickjs / "quickjs-amalgam.c"
    binary, worker, obj = (directory / name for name in ("api", "volt-js-modern", "quickjs.o"))
    cc = shlex.split(os.environ.get("CC", "cc"))
    subprocess.run([*cc, "-O2", "-D_GNU_SOURCE", "-funsigned-char", "-c", source, "-o", obj],
                   cwd=ROOT, timeout=120, check=True)
    subprocess.run([*cc, "-O2", "-Wall", "-Wextra", "-Werror", "-DVOLT_QUICKJS", "-DVOLT_WPT_DIAGNOSTIC",
                    "-isystem", quickjs, "browser/workers/browser_js_worker.c", obj, "-o", worker,
                    "-lseccomp", "-lm", "-pthread"], cwd=ROOT, timeout=30, check=True)
    subprocess.run([ROOT / "volt", FIXTURES / "browser_css_wpt_api.volt", "-o", binary],
                   cwd=ROOT, timeout=60, check=True)
    return binary


def run_api_cases(root, cases, binary):
    results = {}
    upstream = [root / url.lstrip("/") for url in UPSTREAM]
    if not all(path.is_file() for path in upstream):
        raise ValueError("pinned WPT harness files are missing")
    finish = binary.parent / "api-finish.js"
    finish.write_text("voltWptLoad();\n", encoding="utf-8")
    for case in cases:
        if case.kind != "testharness" or not case.path.startswith(API_PREFIXES):
            continue
        key = (case.kind, case.url)
        if (case.url != "/" + case.path or case.extras.get("testdriver") or
                any(part in Path(case.path).name for part in (".sub.", ".https."))):
            results[key] = "NOTRUN", "requires WPT server variants or testdriver", {}
            continue
        try:
            source = (root / case.path).resolve(strict=True)
            if not source.is_relative_to(root):
                raise ValueError("test path is outside the pinned tree")
            if source.with_name(source.name + ".headers").exists():
                raise ApiUnavailable("requires WPT response headers")
            if source.suffix not in (".html", ".htm"):
                raise ApiUnavailable("requires a script document outside this adapter")
            resources = (MEDIA_HELPER,) if case.path.startswith("css/mediaqueries/") else ()
            code = harness_scripts(source.read_text(encoding="utf-8"), resources)
            scripts = []
            name = sha256(case.url.encode()).hexdigest()
            for index, (url, script) in enumerate(code):
                if url:
                    path = (source.parent / url).resolve(strict=True)
                    if not path.is_relative_to(root):
                        raise ValueError("script path is outside the pinned tree")
                else:
                    path = binary.parent / f"{name}-{index}.js"
                    path.write_text(script, encoding="utf-8")
                scripts.append(path)
            completed = subprocess.run([binary, FIXTURES / "css_wpt_api_boot.js", *upstream,
                                        FIXTURES / "css_wpt_api_report.js", *scripts, finish],
                                       capture_output=True, text=True, timeout=8)
            if completed.returncode:
                results[key] = "ERROR", (completed.stderr or completed.stdout).strip() or f"exit {completed.returncode}", {}
            else:
                results[key] = parse_harness_result(completed.stdout)
        except ApiUnavailable as error:
            results[key] = "NOTRUN", str(error), {}
        except (OSError, ValueError, subprocess.TimeoutExpired) as error:
            results[key] = "ERROR", str(error), {}
    return results
