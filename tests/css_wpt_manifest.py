#!/usr/bin/env python3
"""Inventory every pinned WPT CSS test and diagnose static HTML/XHTML tests."""
import argparse
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from functools import partial
from hashlib import sha256
from html.parser import HTMLParser
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import re
import subprocess
import tarfile
import tempfile
from threading import Thread
from urllib.parse import quote, unquote, urlsplit
from xml.parsers import expat

from css_wpt import REVISION, ROOT, pinned_tree, verify_checkout
from css_wpt_api import build_api_worker, run_api_cases


# Canonical digest of the css/ test entries (not support or spec records) from
# `wpt manifest --rebuild --no-download /absolute/path/to/wpt/css` at REVISION.
CSS_MANIFEST_SHA256 = "d5a81d00510df533282b8fe23fc838227ecc176e2f1b400d55b98931bbd3d5bd"
VIEWPORT = (800, 600)
XHTML_EXTENSIONS = (".xht", ".xhtml")
XHTML_NS = "http://www.w3.org/1999/xhtml\x1f"
XML_START_TAG = re.compile(rb"""<(?:"[^"]*"|'[^']*'|[^"'<>])*>""")
XML_UNSUPPORTED_ENTITY = re.compile(rb"&(?!#|amp;|lt;|gt;|quot;|apos;)")
XML_ENCODINGS = {"utf-8", "utf-16", "utf-16be", "utf-16le", "iso-8859-1", "us-ascii"}
TYPE_LIMITS = {
    "testharness": "native testharness/CSSOM adapter needed",
    "print-reftest": "print rendering needed",
    "manual": "manual assessment needed",
    "visual": "manual visual assessment needed",
}


@dataclass(frozen=True)
class Case:
    kind: str
    path: str
    url: str
    references: tuple
    extras: dict


def manifest_files(tree, prefix):
    for name, node in sorted(tree.items()):
        path = f"{prefix}/{name}"
        if isinstance(node, dict):
            yield from manifest_files(node, path)
        else:
            yield path, node[1:]  # WPT manifest leaves start with a file hash.


def read_cases(path):
    data = json.loads(path.read_text(encoding="utf-8"))
    if data["version"] != 9 or data["url_base"] != "/":
        raise ValueError("regenerate the version 9 WPT manifest with the root URL base")
    css = {kind: tree["css"] for kind, tree in data["items"].items()
           if "css" in tree and kind not in ("support", "spec")}
    canonical = json.dumps(css, sort_keys=True, separators=(",", ":"), ensure_ascii=False)
    if sha256(canonical.encode()).hexdigest() != CSS_MANIFEST_SHA256:
        raise ValueError(f"CSS manifest does not match the full pinned revision {REVISION}")
    return [Case(kind, source, "/" + (entry[0] or source),
                 tuple(map(tuple, entry[1])) if kind in ("reftest", "print-reftest") else (), entry[-1])
            for kind, tree in sorted(css.items()) for source, entries in manifest_files(tree, "css")
            for entry in entries]


class StaticMarkup(HTMLParser):
    reason = ""
    references = False

    def __init__(self, crashtest):
        super().__init__()
        self.crashtest = crashtest

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        rel = (attrs.get("rel") or "").lower().split()
        if tag == "link" and any(value in rel for value in ("match", "mismatch")):
            self.references = True
        if tag == "script" or any(name.startswith("on") for name in attrs):
            self.reason = "requires scripting or event execution"
        classes = (attrs.get("class") or "").split()
        if "reftest-wait" in classes:
            self.reason = "requires reftest-wait lifecycle"
        if self.crashtest and "test-wait" in classes:
            self.reason = "requires test-wait lifecycle"
        if tag in ("iframe", "frame", "object", "embed"):
            self.reason = "requires embedded content lifecycle"
        if tag == "meta" and (attrs.get("http-equiv") or "").lower() == "refresh":
            self.reason = "requires document refresh"


class UnsupportedXhtml(Exception):
    pass


def inspect_xhtml(path, parser):
    def element(name, attrs):
        # The skipped-entity callback does not fire for references in attributes.
        context = xml.GetInputContext()
        if context:
            if context.startswith((b"<\x00", b"\x00<")):
                encoding = "utf-16-le" if context.startswith(b"<\x00") else "utf-16-be"
                context = context.decode(encoding, errors="replace").encode()
            tag = XML_START_TAG.match(context)
            if tag and XML_UNSUPPORTED_ENTITY.search(tag[0]):
                raise UnsupportedXhtml("requires XML DTD entity resolution")
        if not name.startswith(XHTML_NS):
            raise UnsupportedXhtml("requires XML namespaces other than XHTML")
        parser.handle_starttag(name[len(XHTML_NS):], attrs)

    def doctype(name, system, public, internal):
        if internal:
            raise UnsupportedXhtml("requires XML DTD processing")

    def processing_instruction(target, data):
        if target == "xml-stylesheet":
            raise UnsupportedXhtml("requires the xml-stylesheet processing instruction")

    def skipped_entity(name, parameter):
        raise UnsupportedXhtml("requires XML DTD entity resolution")

    def declaration(version, encoding, standalone):
        if encoding and encoding.lower() not in XML_ENCODINGS:
            raise UnsupportedXhtml("requires XML encoding " + encoding)

    xml = expat.ParserCreate(namespace_separator="\x1f")
    xml.StartElementHandler = element
    xml.StartDoctypeDeclHandler = doctype
    xml.ProcessingInstructionHandler = processing_instruction
    xml.SkippedEntityHandler = skipped_entity
    xml.XmlDeclHandler = declaration
    try:
        xml.Parse(path.read_bytes(), True)
    except UnsupportedXhtml as error:
        return "NOTRUN", str(error)
    except LookupError as error:
        return "NOTRUN", str(error)
    except expat.ExpatError as error:
        return "ERROR", f"invalid XHTML: {error}"
    return "", ""


def resource_status(root, url, *, reference=False, crashtest=False):
    parts = urlsplit(url)
    if parts.scheme or parts.netloc or not parts.path.startswith("/"):
        return "NOTRUN", "reference requires a different origin"
    path = (root / unquote(parts.path).lstrip("/")).resolve()
    if not path.is_relative_to(root) or not path.is_file():
        return "ERROR", f"missing local resource: {parts.path}"
    if parts.query or ".sub." in path.name or ".https." in path.name or path.with_name(path.name + ".headers").exists():
        return "NOTRUN", "requires WPT server parameters, substitutions, or headers"
    parser = StaticMarkup(crashtest)
    if path.suffix in XHTML_EXTENSIONS:
        status = inspect_xhtml(path, parser)
        if status[0]:
            return status
    elif path.suffix in (".html", ".htm"):
        text = path.read_text(encoding="utf-8", errors="replace")
        if "\0" in text:
            return "NOTRUN", "requires a non-UTF-8 HTML markup inspector"
        parser.feed(text)
        parser.close()
    else:
        return "NOTRUN", "requires a document type other than HTML or XHTML"
    if parser.reason:
        return "NOTRUN", parser.reason
    if reference and parser.references:
        return "NOTRUN", "requires chained reference evaluation"
    return "", ""


def classify(case, inspect):
    if case.kind == "crashtest":
        if case.extras.get("testdriver"):
            return "NOTRUN", "requires testdriver"
        return inspect(case.url, False, True)
    if case.kind != "reftest":
        return "NOTRUN", TYPE_LIMITS.get(case.kind, f"no executor for {case.kind}")
    if any(case.extras.get(field) for field in ("viewport_size", "dpi", "testdriver")):
        return "NOTRUN", "requires a custom viewport, DPI, or testdriver"
    if not case.references or any(relation not in ("==", "!=") for _, relation in case.references):
        return "ERROR", "invalid reference list"
    for url, is_ref in [(case.url, False), *((url, True) for url, _ in case.references)]:
        status, reason = inspect(url, is_ref, False)
        if status:
            return status, reason
    return "", ""


def render(binary, origin, directory, url):
    from browser_visual import Screenshot

    output = directory / (sha256(url.encode()).hexdigest() + ".png")
    address = origin + quote(url, safe="/%?&=:+@!$'()*,-.;_~#[]")
    try:
        result = subprocess.run([binary, address, output], capture_output=True, text=True, timeout=15)
        if result.returncode:
            return None, None, (result.stderr or result.stdout).strip() or f"exit {result.returncode}"
        shot = Screenshot(output)
        if (shot.width, shot.height, shot.stride) != (*VIEWPORT, VIEWPORT[0]):
            raise ValueError("unexpected PNG viewport or stride")
        return output, sha256(shot.pixels).digest(), ""
    except (OSError, ValueError, subprocess.TimeoutExpired) as error:
        return None, None, str(error)


def visual_match(left, right, fuzzy):
    if not fuzzy:
        return left[1] == right[1]
    (min_delta, max_delta), (min_count, max_count) = fuzzy
    if left[1] == right[1]:
        return min_delta == 0 or min_count == 0  # WPT's exact-match shortcut in fuzzy mode.
    from browser_visual import Screenshot

    a, b = (Screenshot(frame[0]).pixels.tobytes() for frame in (left, right))
    delta = count = 0
    for i in range(0, len(a), 4):
        if a[i:i + 4] == b[i:i + 4]:
            continue
        distance = max(abs(a[i + c] - b[i + c]) for c in range(3))
        if distance:
            count += 1
            delta = max(delta, distance)
            if count > max_count or delta > max_delta:
                return False
    return min_delta <= delta and min_count <= count


def compare(case, frames):
    left = frames[case.url]
    if left[2]:
        return "ERROR", left[2]
    if case.kind == "crashtest":
        return "RENDERED", ""
    fuzzy = {tuple(key) if key else None: limits for key, limits in case.extras.get("fuzzy", [])}
    match = []
    for url, relation in case.references:
        right = frames[url]
        if right[2]:
            return "ERROR", f"{url}: {right[2]}"
        equal = visual_match(left, right, fuzzy.get((case.url, url, relation), fuzzy.get(None)))
        if relation == "!=":
            if equal:
                return "FAIL", f"matched mismatch reference {url}"
        else:
            match.append(equal)
    if match and not any(match):
        return "FAIL", "no match reference has equivalent pixels"
    return "MATCH", ""


class QuietHandler(SimpleHTTPRequestHandler):
    extensions_map = {**SimpleHTTPRequestHandler.extensions_map,
                      **dict.fromkeys(XHTML_EXTENSIONS, "application/xhtml+xml")}

    def send_head(self):
        root = Path(self.directory)
        file = Path(self.translate_path(self.path)).resolve()
        if not file.is_relative_to(root) or not file.is_file() or ".git" in file.relative_to(root).parts:
            self.send_error(404)
            return None
        return super().send_head()

    def log_message(self, *args):
        pass


def run_cases(root, cases, binary, jobs):
    resources = {}

    def inspect(url, reference, crashtest):
        key = (url, reference, crashtest)
        if key not in resources:
            try:
                resources[key] = resource_status(root, url, reference=reference, crashtest=crashtest)
            except (OSError, ValueError) as error:
                resources[key] = ("ERROR", str(error))
        return resources[key]

    initial = [classify(case, inspect) for case in cases]
    urls = sorted({url for case, (status, _) in zip(cases, initial) if not status
                   for url in (case.url, *(ref for ref, _ in case.references))})
    print(f"Rendering {len(urls)} unique URLs at {VIEWPORT[0]}×{VIEWPORT[1]}", flush=True)
    with tempfile.TemporaryDirectory(prefix="volt-css-wpt-frames-") as name:
        handler = partial(QuietHandler, directory=root)
        with ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
            thread = Thread(target=server.serve_forever, daemon=True)
            thread.start()
            origin = f"http://127.0.0.1:{server.server_port}"
            try:
                with ThreadPoolExecutor(max_workers=jobs) as pool:
                    frames = dict(zip(urls, pool.map(partial(render, binary, origin, Path(name)), urls)))
            finally:
                server.shutdown()
                thread.join()
        return [result if result[0] else compare(case, frames) for case, result in zip(cases, initial)]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("wpt", type=Path, help=f"full checkout at {REVISION}")
    parser.add_argument("--manifest", type=Path, help="default: MANIFEST.json in the checkout")
    parser.add_argument("--report", type=Path, required=True, help="write the complete JSON report")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--inventory", action="store_true", help="list all tests without rendering")
    mode.add_argument("--quickjs-dir", type=Path, help="also diagnose the synchronous CSS.supports testharness family")
    parser.add_argument("--jobs", type=int, default=min(8, os.cpu_count() or 1))
    args = parser.parse_args()
    root = args.wpt.resolve()
    if not 1 <= args.jobs <= 32:
        parser.error("--jobs must be between 1 and 32")
    try:
        verify_checkout(root)
        cases = read_cases(args.manifest or root / "MANIFEST.json")
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        parser.error(str(error))
    api_results = {}
    if args.inventory:
        results = [("NOTRUN", "inventory only")] * len(cases)
    else:
        try:
            with pinned_tree(root) as tree, tempfile.TemporaryDirectory(prefix="volt-css-wpt-renderer-") as directory:
                binary = Path(directory) / "render"
                subprocess.run([ROOT / "volt", "tests/fixtures/browser_css_wpt.volt", "-o", binary],
                               cwd=ROOT, timeout=60, check=True)
                if args.quickjs_dir:
                    api = build_api_worker(Path(directory), args.quickjs_dir.resolve())
                    api_results = run_api_cases(tree, cases, api)
                results = run_cases(tree, cases, binary, args.jobs)
        except (OSError, ValueError, subprocess.SubprocessError, tarfile.TarError) as error:
            parser.error(str(error))
    modules = defaultdict(Counter)
    tests = []
    totals = Counter()
    for case, (status, reason) in zip(cases, results):
        status, reason, details = api_results.get((case.kind, case.url), (status, reason, {}))
        module = case.path.split("/", 2)[1]
        modules[module][status] += 1
        totals[status] += 1
        tests.append({"url": case.url, "type": case.kind, "status": status, "reason": reason, **details})
    report = {"schema": 3, "wpt_revision": REVISION, "css_manifest_sha256": CSS_MANIFEST_SHA256,
              "viewport": VIEWPORT, "inventory_only": args.inventory, "css_supports_testharness": bool(args.quickjs_dir),
              "total": len(cases), "by_type": Counter(case.kind for case in cases),
              "results": totals, "modules": modules, "tests": tests}
    args.report.write_text(json.dumps(report, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(f"{len(cases)} pinned WPT CSS tests: " + ", ".join(f"{key}={totals[key]}" for key in sorted(totals)))
    print(f"Full report: {args.report}")
    # A diagnostic screenshot match is not an upstream WPT pass. This runner
    # deliberately cannot turn a partial run green by dropping unsupported tests.
    return 0 if args.inventory else 1


if __name__ == "__main__":
    raise SystemExit(main())
