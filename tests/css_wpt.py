#!/usr/bin/env python3
"""Compare a pinned subset of upstream WPT CSS reftests, without network access."""
import argparse
from contextlib import contextmanager
from pathlib import Path
import subprocess
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parent.parent
REVISION = "d4e396e941a08a79a09ff8fe190e2d4d013e6024"
REFTESTS = (
    ("css-variables/wide-keyword-fallback-002.html", "css-variables/wide-keyword-fallback-002-ref.html"),
    *((f"css-variables/variable-declaration-{n}.html", f"css-variables/variable-declaration-{n}-ref.html")
      for n in range(15, 19)),
    *((f"css-variables/variable-declaration-{n}.html", "css-variables/support/color-green-ref.html")
      for n in range(19, 23)),
    *((f"css-conditional/at-supports-{n}.html", "css-conditional/at-supports-001-ref.html")
      for n in ("002", "004", "009", "014", "selector-001")),
    ("css-conditional/at-supports-029.html", "css-conditional/at-supports-027-ref.html"),
    ("css-conditional/at-media-001.html", "css-conditional/at-supports-001-ref.html"),
    ("css-conditional/at-media-whitespace-optional-001.html", "css-conditional/reference/background-lime.html"),
    ("css-cascade/all-prop-inherit-color.html", "css-cascade/reference/ref-green-text.html"),
    ("css-conditional/at-supports-010.html", "css-conditional/at-supports-001-ref.html"),
    ("CSS2/positioning/position-relative-032.xht", "CSS2/positioning/position-relative-032-ref.xht"),
    *((f"CSS2/text/{name}.xht", f"CSS2/text/{reference}.xht") for name, reference in (
        ("text-indent-113", "text-indent-113-ref-margin"),
        ("text-indent-115", "text-indent-115-ref-block-margin"),
        ("text-indent-overflow-002", "text-indent-overflow-002-ref"),
    )),
    *((f"CSS2/margin-padding-clear/{name}.xht", f"CSS2/margin-padding-clear/{name}-ref.xht")
      for name in ("margin-collapse-003", "margin-left-007", "margin-left-019", "margin-left-031")),
    *((f"CSS2/borders/{name}.xht", f"CSS2/borders/{reference}-ref.xht") for name, reference in (
        ("border-top-005", "border-top-005"), ("border-left-005", "border-left-005"),
        ("border-right-006", "border-right-001"), ("border-bottom-006", "border-bottom-001"),
        *((f"border-width-{n:03d}", f"border-width-{n:03d}") for n in (2, 3, 4, 6)),
    )),
    *((f"css-values/q-unit-case-insensitivity-{n:03d}.html", "reference/ref-filled-green-100px-square.xht") for n in (1, 2)),
    *((f"css-masking/clip/clip-absolute-positioned-{n:03d}.html", "css-masking/clip/reference/clip-absolute-positioned-ref.html") for n in (1, 2)),
    *((f"css-masking/clip/clip-negative-values-{n:03d}.html", f"css-masking/clip/reference/clip-{suffix}-ref.html")
      for n, suffix in ((1, "full"), (2, "full"), (3, "vertical-stripe"), (4, "horizontal-stripe"))),
    ("css-masking/clip/clip-no-stacking-context.html", "css-masking/clip/clip-no-stacking-context-ref.html"),
    ("css-masking/clip/clip-rect-auto-001.html", "css-masking/clip/reference/clip-overflow-hidden-ref.html"),
    *((f"css-color/t32-opacity-{name}.xht", f"css-color/t32-opacity-{reference}-ref.html") for name, reference in (
        ("basic-0.0-a", "basic-0.0-a"), ("clamping-0.0-b", "basic-0.0-a"),
        ("offscreen-b", "offscreen-b"), ("offscreen-with-alpha-c", "offscreen-with-alpha-c"),
        ("zorder-c", "zorder-c"),
    )),
    *((f"css-contain/{name}.html", "reference/ref-filled-green-100px-square.xht")
      for name in ("contain-layout-006", "contain-layout-007", "contain-paint-009")),
    ("css-contain/contain-layout-containing-block-fixed-001.html", "css-contain/contain-paint-containing-block-fixed-001-ref.html"),
    ("css-contain/contain-paint-015.html", "reference/pass_if_pass_below.html"),
    ("css-contain/contain-paint-048.html", "css-contain/reference/ref-if-there-is-no-red.xht"),
    *((f"css-contain/{name}.html", "reference/ref-filled-green-100px-square.xht")
      for name in ("contain-inline-size-flex", "contain-inline-size-grid", "contain-inline-size-regular-container", "contain-size-borders")),
    *((f"css-contain/{name}.html", f"css-contain/{name}-ref.html")
      for name in ("contain-size-block-001", "contain-size-flex-001")),
    ("css-contain/contain-size-006.html", "css-contain/reference/pass_if_pass_below_clipped.html"),
    ("css-contain/contain-paint-size-001.html", "css-contain/reference/contain-paint-size-001-ref.html"),
    *((f"css-contain/contain-{name}.html", "css-contain/contain-paint-ignored-cases-no-principal-box-001-ref.html")
      for name in ("layout-ignored-cases-no-principal-box-001", "paint-ignored-cases-no-principal-box-001")),
    ("css-contain/contain-layout-ignored-cases-no-principal-box-003.html", "css-contain/contain-layout-ignored-cases-no-principal-box-003-ref.html"),
    *((f"css-display/display-contents-{name}.html", "css-display/display-contents-pass-no-red-ref.html")
      for name in ("block-001", "inline-001", "oof-001", "oof-002")),
    *((f"css-display/display-contents-{name}.html", f"css-display/display-contents-{name}-ref.html")
      for name in ("block-002", "sharing-001", "text-only-001", "whitespace-inside-inline")),
    *((f"CSS2/generated-content/{side}-content-display-{n:03d}.xht", "CSS2/generated-content/after-content-display-002-ref.xht")
      for side in ("before", "after") for n in (8, 9, 10)),
    *((f"css-overflow/clip-{n:03d}.html", f"css-overflow/clip-{n:03d}-ref.html") for n in (3, 4, 5)),
    *((f"css-overflow/clip-{n:03d}.html", "reference/ref-filled-green-100px-square-only.html") for n in (6, 7)),
    ("css-overflow/clip-008.html", "reference/ref-filled-green-100px-square.xht"),
    *((f"css-overflow/overflow-clip-margin-{n}.html", f"css-overflow/overflow-clip-margin-{n}-ref.html")
      for n in ("001", "004", "011", "visual-box", "visual-box-and-value")),
    *((f"css-overflow/overflow-clip-margin-{n:03d}.html", "reference/ref-filled-green-100px-square-only.html")
      for n in (13, 14, 15, 18)),
    ("css-cascade/import-conditional-002.html", "css-cascade/reference/ref-filled-green-100px-square.xht"),
    ("css-cascade/import-conditional-001.html", "css-cascade/reference/ref-filled-green-100px-square.xht"),
    *((f"css-cascade/revert-layer-{n:03d}.html", "css-cascade/reference/ref-filled-green-100px-square.xht")
      for n in (1, 2, 3, 5, 7, 9, 12)),
    *((f"mediaqueries/{name}.html", "reference/ref-filled-green-100px-square.xht")
      for name in ("aspect-ratio-001", "aspect-ratio-004", "mq-case-insensitive-001", "mq-invalid-media-type-006",
                   "mq-invalid-media-type-layer-001", "mq-range-001", "negation-001", "negation-002")),
    ("selectors/not-links.html", "selectors/not-links-ref.html"),
    ("selectors/is-where-pseudo-elements.html", "selectors/is-where-pseudo-elements-ref.html"),
    *((f"selectors/selectors-4/lang-{n:03d}.html", "selectors/selectors-4/lang-000-ref.html")
      for n in (0, 9, 15, 21, 22, 25)),
    *((f"selectors/has-style-sharing-{kind}{n:03d}.html", f"selectors/has-style-sharing-{kind}{n:03d}-ref.html")
      for kind, count in (("", 7), ("pseudo-", 8)) for n in range(1, count + 1)),
    *((f"selectors/{name}.html", f"selectors/{name}-ref.html") for name in (
        "nth-child-of-classname", "nth-child-of-complex-selector", "nth-child-of-compound-selector",
        "nth-child-of-no-space-after-of", "nth-child-of-pseudo", "nth-last-child-of-classname",
        "nth-last-child-of-complex-selector", "nth-last-child-of-compound-selector",
        "nth-last-child-of-style-sharing-1", "nth-last-child-of-style-sharing-2",
    )),
    *((f"css-values/{name}.html", f"css-values/{name}-ref.html") for name in (
        "calc-width-block-1", "calc-margin-block-1", "calc-padding-block-1",
        "calc-border-radius-1", "calc-rounding-001", "calc-rounding-002",
    )),
    *((f"css-values/calc-{bound}-width-block-1.html", "css-values/calc-width-block-1-ref.html")
      for bound in ("min", "max")),
    *((f"css-values/{name}.html", "css-values/reference/all-green.html") for name in (
        "vh-calc-support", "vh-calc-support-pct", "calc-in-calc", "calc-in-max",
    )),
    *((f"css-values/calc-offsets-{name}-1.html", f"css-values/calc-offsets-{name}-1-ref.html")
      for name in ("absolute-top", "relative-top", "relative-left")),
    *((f"css-transforms/transform-origin-{number}.html", "css-transforms/transform-origin-ref-2.html")
      for number in ("003", "004", "005")),
    *((f"css-transforms/transform-origin-{number:03d}.html", "css-transforms/transform-origin-007-ref.html")
      for number in range(7, 13)),
    ("css-transforms/transform-origin-01.html", "css-transforms/reference/transform-origin-01-ref.html"),
    ("css-transforms/transform-origin.html", "css-transforms/reference/transform-origin-ref.html"),
)


def verify_checkout(root):
    top, head = subprocess.check_output(
        ["git", "--no-replace-objects", "-C", root, "rev-parse", "--show-toplevel", "HEAD"],
        text=True, stderr=subprocess.PIPE, timeout=15,
    ).splitlines()
    if Path(top).resolve() != root or head != REVISION:
        raise ValueError(f"expected the root of a WPT checkout at {REVISION}")


@contextmanager
def pinned_tree(root, *paths):
    """Read fixtures from the commit, never from the checkout's working files."""
    verify_checkout(root)
    with tempfile.TemporaryDirectory(prefix="volt-css-wpt-tree-") as name:
        cmd = ["git", "--no-replace-objects", "-C", root, "archive", "--format=tar", REVISION]
        with subprocess.Popen([*cmd, "--", *paths] if paths else cmd, stdout=subprocess.PIPE) as git:
            with git.stdout, tarfile.open(fileobj=git.stdout, mode="r|") as contents:
                contents.extractall(name, filter="data")
            if git.wait() != 0:
                raise ValueError(f"unable to extract WPT files from {REVISION}")
        yield Path(name)


def capture(browser, source, output):
    from browser_visual import Screenshot

    result = subprocess.run([browser, "--screenshot", output, source], capture_output=True,
                            text=True, timeout=10)
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or f"browser exited with status {result.returncode}")
    frame = Screenshot(output)
    if (frame.width, frame.height) != (640, 480):
        raise ValueError("expected a 640×480 browser screenshot")
    return frame.pixels


def run_smoke(browser, css):
    missing = sorted({path for pair in REFTESTS for path in pair if not (css / path).is_file()})
    if missing:
        raise ValueError(f"missing WPT files from {REVISION}: {', '.join(missing)}")

    failures = 0
    with tempfile.TemporaryDirectory(prefix="volt-css-wpt-") as directory:
        output = Path(directory) / "frame.png"
        for test, reference in REFTESTS:
            try:
                matches = capture(browser, css / test, output) == capture(browser, css / reference, output)
                if not matches:
                    raise ValueError("pixels differ from the WPT reference")
            except (OSError, RuntimeError, ValueError, subprocess.TimeoutExpired) as error:
                failures += 1
                print(f"FAIL {test}: {error}")
            else:
                print(f"PASS {test}")
    print(f"{len(REFTESTS) - failures}/{len(REFTESTS)} selected WPT CSS reftests passed")
    return int(failures != 0)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("wpt", type=Path, help=f"root of a local WPT checkout at {REVISION}")
    parser.add_argument("--browser", type=Path, default=ROOT / "apps/bin/browser")
    args = parser.parse_args()
    browser = args.browser.resolve()
    if not browser.is_file():
        parser.error(f"browser not found: {browser}; run make browser")
    try:
        with pinned_tree(args.wpt.resolve(), "css") as tree:
            return run_smoke(browser, tree / "css")
    except (OSError, ValueError, subprocess.SubprocessError, tarfile.TarError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    raise SystemExit(main())
