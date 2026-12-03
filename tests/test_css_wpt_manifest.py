#!/usr/bin/env python3
"""Test the diagnostic WPT inventory and result classification without a browser."""
from hashlib import sha256
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from css_wpt import pinned_tree
from css_wpt_api import ApiUnavailable, MEDIA_HELPER, harness_scripts, parse_harness_result
from css_wpt_manifest import Case, classify, compare, inspect_resource, read_cases


def resource_status(root, url, *, crashtest=False):
    return inspect_resource(root, url, crashtest=crashtest)[:2]


class CssWptManifest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name).resolve()

    def test_pinned_manifest_includes_variants_and_rejects_partial_input(self):
        css = {"testharness": {"one": {"a.html": ["hash", [None, {}], ["css/one/a.html?case=2", {}]]}},
               "reftest": {"two": {"b.html": ["hash", [None, [["/css/two/ref.html", "=="]], {}]]}}}
        expected = sha256(json.dumps(css, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode()).hexdigest()
        data = {"version": 9, "url_base": "/", "items": {kind: {"css": tree} for kind, tree in css.items()}}
        data["items"]["support"] = {"css": {"support": {"asset.png": ["hash"]}}}
        manifest = self.root / "MANIFEST.json"
        manifest.write_text(json.dumps(data))
        with patch("css_wpt_manifest.CSS_MANIFEST_SHA256", expected):
            cases = read_cases(manifest)
            self.assertEqual([case.url for case in cases], ["/css/two/b.html", "/css/one/a.html", "/css/one/a.html?case=2"])
            self.assertEqual(cases[0].references, (("/css/two/ref.html", "=="),))
            del data["items"]["testharness"]
            manifest.write_text(json.dumps(data))
            with self.assertRaisesRegex(ValueError, "full pinned revision"):
                read_cases(manifest)

    def test_unavailable_modes_are_not_reported_as_matches(self):
        html = self.root / "test.html"
        for markup in ('<script src="test.js"></script>', '<html class="reftest-wait">', '<div onload="run()">'):
            html.write_text(markup)
            self.assertEqual(resource_status(self.root, "/test.html")[0], "NOTRUN")
        html.write_text("<div>Static HTML</div>")
        case = Case("reftest", "test.html", "/test.html", (("/missing.html", "=="),), {})
        def inspect(url, crashtest):
            return resource_status(self.root, url, crashtest=crashtest)

        self.assertEqual(classify(case, inspect)[0], "ERROR")
        self.assertEqual(classify(Case("testharness", "test.html", "/test.html", (), {}), None)[0], "NOTRUN")

    def test_reftest_and_reference_can_be_separate_tests(self):
        (self.root / "test.html").write_text('<link rel="match" href="ref.xht"><div>first</div>')
        (self.root / "ref.xht").write_text('<html xmlns="http://www.w3.org/1999/xhtml">'
                                          '<link rel="mismatch" href="other.html"/><div>first</div></html>')
        (self.root / "other.html").write_text("<div>second</div>")
        first = Case("reftest", "test.html", "/test.html", (("/ref.xht", "=="),), {})
        second = Case("reftest", "ref.xht", "/ref.xht", (("/other.html", "!="),), {})
        frames = {url: (None, b"same", "") for url in ("/test.html", "/ref.xht", "/other.html")}
        def inspect(url, crashtest):
            return resource_status(self.root, url, crashtest=crashtest)

        for case in (first, second):
            self.assertEqual(classify(case, inspect), ("", ""))
        self.assertEqual(compare(first, frames)[0], "MATCH")
        self.assertEqual(compare(second, frames)[0], "FAIL")

    def test_synchronous_inline_script_mode_keeps_lifecycle_limits(self):
        html = self.root / "test.html"
        html.write_text('<script>var answer = 42;</script><script type="text/javascript">answer++;</script>')
        self.assertEqual(resource_status(self.root, "/test.html")[0], "NOTRUN")
        self.assertEqual(inspect_resource(self.root, "/test.html", allow_scripts=True), ("", "", 2))
        for markup in ('<script src="outer.js"></script>', '<script type="module">answer++;</script>',
                       '<div onload="run()"></div>', '<html class="reftest-wait"><script>ready()</script>',
                       '<script>onload = () => ready();</script>', '<script>requestAnimationFrame(ready);</script>',
                       '<script>window.addEventListener("load", ready);</script>',
                       '<script>unfinished', '<template><script>never()</script></template>'):
            with self.subTest(markup=markup):
                html.write_text(markup)
                self.assertEqual(inspect_resource(self.root, "/test.html", allow_scripts=True)[0], "NOTRUN")

    def test_static_crash_diagnostic_requires_render_and_does_not_skip_lifecycle(self):
        html = self.root / "crash.html"
        case = Case("crashtest", "crash.html", "/crash.html", (), {})

        def inspect(url, crashtest):
            return resource_status(self.root, url, crashtest=crashtest)

        self.assertEqual(classify(case, inspect)[0], "ERROR")
        for markup in ('<html class="test-wait"><p>Waiting', '<script src="crash.js"></script>',
                       '<iframe src="child.html"></iframe>'):
            with self.subTest(markup=markup):
                html.write_text(markup)
                self.assertEqual(classify(case, inspect)[0], "NOTRUN")
        html.write_text('<!doctype html><div style="display:grid">Layout</div>')
        self.assertEqual(classify(case, inspect), ("", ""))
        self.assertEqual(compare(case, {case.url: (None, b"pixels", "")}), ("RENDERED", ""))
        self.assertEqual(compare(case, {case.url: (None, None, "process exited")}), ("ERROR", "process exited"))
        self.assertEqual(classify(Case("crashtest", "crash.html", "/crash.html", (), {"testdriver": True}), inspect),
                         ("NOTRUN", "requires testdriver"))

    def test_xhtml_inspection_distinguishes_actual_elements_from_cdata(self):
        path = self.root / "test.xht"
        root = '<h:html xmlns:h="http://www.w3.org/1999/xhtml">'
        path.write_text(root + '<h:style><![CDATA[div::before{content:"<script>"}]]></h:style></h:html>')
        self.assertEqual(resource_status(self.root, "/test.xht"), ("", ""))
        for markup in ('<h:script/>', '<h:div onclick="run()"/>', '<h:html class="reftest-wait"/>',
                       '<svg xmlns="http://www.w3.org/2000/svg"/>', '<?xml-stylesheet href="style.css"?>'):
            with self.subTest(markup=markup):
                path.write_text(root + markup + '</h:html>')
                self.assertEqual(resource_status(self.root, "/test.xht")[0], "NOTRUN")
        path.write_text(root + '<h:div></h:html>')
        self.assertEqual(resource_status(self.root, "/test.xht")[0], "ERROR")
        path.write_text('<!DOCTYPE h:html SYSTEM "urn:example:legacy-xhtml">' + root +
                        '<h:div title="One&nbsp;Two"/></h:html>')
        self.assertEqual(resource_status(self.root, "/test.xht"), ("NOTRUN", "requires XML DTD entity resolution"))
        for encoding in ("Shift_JIS", "ISO-8859-2", "unknown-test-encoding"):
            path.write_text(f'<?xml version="1.0" encoding="{encoding}"?>{root}</h:html>')
            self.assertEqual(resource_status(self.root, "/test.xht")[0], "NOTRUN")
        path.write_text(root + '<h:object data="example.html"/></h:html>')
        self.assertEqual(resource_status(self.root, "/test.xht"), ("NOTRUN", "requires embedded content lifecycle"))

    def test_pinned_tree_ignores_edited_files_and_untracked_sidecars(self):
        def git(*args):
            return subprocess.check_output(["git", *args], cwd=self.root, text=True, stderr=subprocess.PIPE)

        git("init", "--quiet")
        html = self.root / "test.html"
        html.write_text("<!doctype html><p>from the commit")
        git("add", "test.html")
        git("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
            "-c", "commit.gpgsign=false", "commit", "-qm", "Add pinned fixture")
        revision = git("rev-parse", "HEAD").strip()
        html.write_text("<script>throw new Error()</script>")
        (self.root / "test.html.headers").write_text("X-Override: untracked\n")
        with patch("css_wpt.REVISION", revision), pinned_tree(self.root) as tree:
            self.assertEqual((tree / "test.html").read_text(), "<!doctype html><p>from the commit")
            self.assertEqual(resource_status(tree, "/test.html"), ("", ""))
            self.assertFalse((tree / "test.html.headers").exists())
        with patch("css_wpt.REVISION", "0" * 40), self.assertRaisesRegex(ValueError, "WPT checkout"):
            with pinned_tree(self.root):
                    self.fail("an unpinned checkout was accepted")

    def test_feature_api_adapter_keeps_scripts_and_assertion_failures(self):
        markup = ('<script src="/resources/testharness.js"></script>'
                  '<script src="/resources/testharnessreport.js"></script>'
                  '<script>test(() => assert_true(1 < 2));</script>')
        self.assertEqual(harness_scripts(markup), [(None, 'test(() => assert_true(1 < 2));')])
        media = markup.replace('<script>test', f'<script type="text/javascript" src="{MEDIA_HELPER}"></script><script>test')
        with self.assertRaises(ApiUnavailable):
            harness_scripts(media)
        self.assertEqual(harness_scripts(media, (MEDIA_HELPER,)),
                         [(MEDIA_HELPER, ""), (None, 'test(() => assert_true(1 < 2));')])
        for invalid in (markup.replace('testharnessreport.js', 'other.js'),
                        markup + '<div id="testElement"></div>',
                        markup + '<script type="module">test(() => false);</script>',
                        markup + '<script>unfinished'):
            with self.assertRaises(ApiUnavailable):
                harness_scripts(invalid)
        payload = [0, None, [["first", 0, None], ["second", 1, "expected true"]]]
        status, _, details = parse_harness_result(json.dumps(payload))
        self.assertEqual(status, "FAIL")
        self.assertEqual(details["subtests"], payload[2])
        self.assertEqual(parse_harness_result('[0,null,[["only",0,null]]]')[0], "ASSERTIONS_OK")
        for broken in ('[0,null,[]]', '[0,null,[["only",-1,null]]]', '[0,null,[["only",0,null]]',
                       '[1,"harness error",[["only",0,null]]]'):
            self.assertEqual(parse_harness_result(broken)[0], "ERROR")
        self.assertEqual(parse_harness_result('[1,"harness error",[]]')[:2], ("ERROR", "harness error"))

    def test_match_alternatives_and_mismatch_references_all_count(self):
        case = Case("reftest", "a.html", "/a.html", (("/b", "=="), ("/c", "=="), ("/d", "!=")), {})
        frames = {"/a.html": (None, b"a", ""), "/b": (None, b"b", ""),
                  "/c": (None, b"a", ""), "/d": (None, b"d", "")}
        self.assertEqual(compare(case, frames)[0], "MATCH")
        frames["/d"] = (None, b"a", "")
        self.assertEqual(compare(case, frames)[0], "FAIL")
        frames["/d"] = (None, None, "render failed")
        self.assertEqual(compare(case, frames)[0], "ERROR")


if __name__ == "__main__":
    unittest.main()
