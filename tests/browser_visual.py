#!/usr/bin/env python3
"""Exercise the window's renderer through the headless screenshot entry point."""
import base64
from array import array
from contextlib import contextmanager
import ctypes
from functools import partial
import gzip
import http.server
import os
from pathlib import Path
import struct
import subprocess
import tempfile
import threading
import unittest
import zlib


ROOT = Path(__file__).resolve().parent.parent
JPEG = base64.b64decode(
    "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAQDAwQDAwQEAwQFBAQFBgoHBgYGBg0J"
    "CggKDw0QEA8NDw4RExgUERIXEg4PFRwVFxkZGxsbEBQdHx0aHxgaGxr/2wBDAQQF"
    "BQYFBgwHBwwaEQ8RGhoaGhoaGhoaGhoaGhoaGhoaGhoaGhoaGhoaGhoaGhoaGhoa"
    "GhoaGhoaGhoaGhoaGhr/wAARCAAEAAQDASIAAhEBAxEB/8QAFQABAQAAAAAAAAAA"
    "AAAAAAAAAAb/xAAUEAEAAAAAAAAAAAAAAAAAAAAA/8QAFQEBAQAAAAAAAAAAAAAA"
    "AAAABgf/xAAUEQEAAAAAAAAAAAAAAAAAAAAA/9oADAMBAAIRAxEAPwCVAWAFf//Z"
)
WEBP = base64.b64decode("UklGRh4AAABXRUJQVlA4TBEAAAAvA8AAAAfQtwoVuP+BiOh/AAA=")


def png_chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


def square_png(width=4, height=4):
    header = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    scanline = b"\0" + b"\x08\x98\xb0\xff" * 4
    return (b"\x89PNG\r\n\x1a\n" + png_chunk(b"IHDR", header)
            + png_chunk(b"IDAT", zlib.compress(scanline * 4)) + png_chunk(b"IEND", b""))


class Screenshot:
    cairo = ctypes.CDLL("libcairo.so.2")
    signatures = {
        "cairo_image_surface_create_from_png": ([ctypes.c_char_p], ctypes.c_void_p),
        "cairo_surface_status": ([ctypes.c_void_p], ctypes.c_int),
        "cairo_surface_flush": ([ctypes.c_void_p], None),
        "cairo_image_surface_get_data": ([ctypes.c_void_p], ctypes.POINTER(ctypes.c_uint32)),
        "cairo_image_surface_get_stride": ([ctypes.c_void_p], ctypes.c_int),
        "cairo_image_surface_get_width": ([ctypes.c_void_p], ctypes.c_int),
        "cairo_image_surface_get_height": ([ctypes.c_void_p], ctypes.c_int),
        "cairo_surface_destroy": ([ctypes.c_void_p], None),
    }
    for name, (args, result) in signatures.items():
        func = getattr(cairo, name)
        func.argtypes, func.restype = args, result

    def __init__(self, path):
        c = self.cairo
        image = c.cairo_image_surface_create_from_png(os.fsencode(path))
        try:
            if c.cairo_surface_status(image):
                raise ValueError(f"could not decode screenshot {path}")
            self.width = c.cairo_image_surface_get_width(image)
            self.height = c.cairo_image_surface_get_height(image)
            self.stride = c.cairo_image_surface_get_stride(image) // 4
            c.cairo_surface_flush(image)
            self.pixels = array("I")
            self.pixels.frombytes(ctypes.string_at(c.cairo_image_surface_get_data(image), self.stride * self.height * 4))
        finally:
            c.cairo_surface_destroy(image)

    def rgb(self, x, y):
        return self.pixels[y * self.stride + x] & 0xFFFFFF


class BrowserVisual(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        temp = tempfile.TemporaryDirectory(prefix="volt-visual-")
        cls.addClassCleanup(temp.cleanup)
        cls.directory = Path(temp.name)
        cls.binary = cls.directory / "browser"
        subprocess.run([str(ROOT / "volt"), "browser/browser.volt", "-o", str(cls.binary)],
                       cwd=ROOT, timeout=30, check=True, capture_output=True)

    def setUp(self):
        temp = tempfile.TemporaryDirectory(dir=self.directory)
        self.addCleanup(temp.cleanup)
        self.site = Path(temp.name)

    def render(self, page, fragment=""):
        if not str(page).startswith("http"):
            local = self.site / "index.html"
            local.write_text(page, encoding="utf-8")
            page = local
        output = self.site / "frame.png"
        rendered = subprocess.run([str(self.binary), "--screenshot", str(output), str(page) + fragment],
                                  cwd=self.site, capture_output=True, text=True, timeout=6)
        self.assertEqual(rendered.returncode, 0, rendered.stdout + rendered.stderr)
        image = Screenshot(output)
        self.assertEqual((image.width, image.height), (640, 480))
        return image

    def test_linked_cascade_grid_media_and_png(self):
        (self.site / "theme.css").write_text('''
* { box-sizing: border-box; }
body { margin: 0; background: #f3f4f5; }
main { max-width: 420px; margin: 20px auto; padding: 10px; background: #d7e3ef; }
.cards { display:grid; grid-template-columns:repeat(2, 1fr); gap: 10px; }
article { min-height: 42px; padding: 6px; background: #ff0000; }
@media screen and (min-width: 600px) and (max-width: 650px) { article { background: rgb(32, 104, 153); } }
@media (max-width: 500px) { article { background: black; } }
''', encoding="utf-8")
        (self.site / "mark.png").write_bytes(square_png())
        image = self.render('''<link rel="stylesheet" href="theme.css?version=1">
<style>article + article { color: red } .second { background: #e29a4f; }</style>
<body><main><section class="cards"><article>A</article><article class="second">B</article></section>
<img src="mark.png" width="42" height="32" alt="Mark"></main></body>''')
        self.assertEqual(image.rgb(10, 10), 0xF3F4F5)
        self.assertEqual(image.rgb(112, 22), 0xD7E3EF)
        self.assertEqual(image.rgb(175, 56), 0x206899)
        self.assertEqual(image.rgb(385, 56), 0xE29A4F)
        self.assertEqual(image.rgb(319, 56), 0xD7E3EF)
        self.assertEqual(image.rgb(139, 87), 0x0898B0)

    def test_visibility_hides_paint_without_removing_layout_or_visible_descendants(self):
        image = self.render('''<!doctype html><style>body{margin:0}
main{visibility:hidden;height:30px;background:red;border:2px solid red}
main div{height:10px;width:20px;background:red}
main .shown{visibility:visible;background:#227755}
main::after{content:'';display:block;visibility:visible;height:10px;width:20px;background:#225577}
section{visibility:hidden} section div{all:initial;display:block;width:20px;height:10px;background:#775599}
aside{height:10px;width:20px;background:#446633}
</style><main><div></div><div class="shown"></div></main><section><div></div></section><aside></aside>''')
        self.assertEqual([image.rgb(5, y) for y in (1, 5, 15, 25, 33, 35, 45)],
                         [0xFFFFFF, 0xFFFFFF, 0x227755, 0x225577, 0xFFFFFF, 0x775599, 0x446633])

    def test_clip_rect_limits_positioned_paint_and_descendants_after_transforms(self):
        image = self.render('''<!doctype html><style>body{margin:0}
.outer{position:absolute;top:10px;left:10px;width:48px;height:30px;background:red;
       clip:rect(5px, .375in, auto, 5px);transform:translateX(10px)}
.inner{position:absolute;top:0;left:0;width:70px;height:30px;background:#227755;
       clip:rect(-2px 35px 20px 0);transform:translateX(10px)}
.empty{position:fixed;top:50px;width:20px;height:20px;background:red;clip:rect(0, 0, 0, 0)}
.relative{position:relative;top:80px;top:++5px;width:20px;height:20px;background:#225577;clip:rect(0, 0, 0, 0)}
</style><div class="outer"><div class="inner"></div></div><div class="empty"></div><div class="relative"></div>''')
        self.assertEqual([image.rgb(x, y) for x, y in ((24, 15), (29, 14), (34, 15), (55, 29), (56, 29), (34, 30), (5, 55), (5, 85))],
                         [0xFFFFFF, 0xFFFFFF, 0x227755, 0x227755, 0xFFFFFF, 0xFF0000, 0xFFFFFF, 0x225577])

    def test_clip_rect_equivalent_absolute_edges_are_empty(self):
        image = self.render('''<!doctype html><style>body{margin:0}
a{position:absolute;top:0;left:0;width:20px;height:20px;background:red;
  clip:rect(0,calc(4.5px),20px,4.7625q);transform:scaleX(10);transform-origin:0 0}
</style><a href="#bad"></a>''')
        self.assertEqual(image.rgb(44, 5), 0xFFFFFF)

    def test_overflow_clips_to_padding_box_with_independent_axes(self):
        image = self.render('''<!doctype html><style>body{margin:0}
section{position:absolute;top:20px;width:30px;height:20px;padding:4px;border:2px solid red;overflow:clip}
section div{position:absolute;top:-10px;left:-10px;width:70px;height:60px;background:#227755}
.both{left:20px;transform:translateX(10px)} .x{left:130px;overflow:visible;overflow-x:clip}
.hidden{left:230px;overflow-x:clip;overflow-y:hidden}
</style><section class="both"><div></div></section><section class="x"><div></div></section>
<section class="hidden"><div></div></section>''')
        points = ((31, 30), (32, 30), (69, 30), (70, 30), (32, 21), (32, 22), (32, 50),
                  (131, 12), (132, 12), (170, 12), (232, 12), (232, 22))
        self.assertEqual([image.rgb(x, y) for x, y in points],
                         [0xFF0000, 0x227755, 0x227755, 0xFF0000, 0xFF0000, 0x227755, 0xFF0000,
                          0xFFFFFF, 0x227755, 0xFFFFFF, 0xFFFFFF, 0x227755])

    def test_out_of_flow_child_is_not_clipped_by_an_ancestor_inside_its_containing_block(self):
        image = self.render('''<!doctype html><style>body{margin:0}
main{position:relative;overflow:hidden;width:80px;height:60px;background:#eeeeee}
section{overflow:clip;width:40px;height:40px;background:#775599}
div{position:absolute;left:20px;top:20px;width:80px;height:20px;background:#227755}
aside{width:20px;height:40px;background:#225577}
</style><main><section><div></div><aside></aside></section></main>''')
        points = ((10, 30), (30, 30), (45, 30), (79, 30), (80, 30), (90, 30))
        self.assertEqual([image.rgb(x, y) for x, y in points],
                         [0x225577, 0x227755, 0x227755, 0x227755, 0xFFFFFF, 0xFFFFFF])

    def test_overflow_rounds_the_padding_clip_only_when_both_axes_clip(self):
        image = self.render('''<!doctype html><style>body{margin:0}
section{position:absolute;top:10px;width:40px;height:40px;border-radius:20px;overflow:clip}
.single{left:60px;overflow-y:visible}
section div{width:40px;height:50px;background:#227755}
</style><section><div></div></section><section class="single"><div></div></section>''')
        points = ((1, 11), (20, 11), (20, 51), (61, 11), (80, 51))
        self.assertEqual([image.rgb(x, y) for x, y in points],
                         [0xFFFFFF, 0x227755, 0xFFFFFF, 0x227755, 0x227755])

    def test_overflow_clip_margin_uses_the_selected_box_and_signed_offset(self):
        image = self.render('''<!doctype html><style>body{margin:0}
section{position:absolute;left:20px;width:30px;height:20px;padding:5px;border:2px solid red;overflow:clip}
div{position:absolute;top:-20px;left:-20px;width:90px;height:80px;background:#227755}
.border{top:20px;overflow-clip-margin:3px border-box}
.content{top:80px;overflow-clip-margin:content-box 1px}
.inset{top:140px;overflow:hidden;overflow-clip-margin:padding-box -3px}
.clamped{top:200px;overflow:auto;overflow-clip-margin:border-box 8px}
</style><section class="border"><div></div></section><section class="content"><div></div></section>
<section class="inset"><div></div></section><section class="clamped"><div></div></section>''')
        points = ((16, 30), (17, 30), (66, 30), (67, 30), (25, 90), (26, 90), (57, 90), (58, 90),
                  (24, 150), (25, 150), (21, 210), (22, 210))
        self.assertEqual([image.rgb(x, y) for x, y in points],
                         [0xFFFFFF, 0x227755, 0x227755, 0xFFFFFF, 0xFFFFFF, 0x227755, 0x227755, 0xFFFFFF,
                          0xFFFFFF, 0x227755, 0xFF0000, 0x227755])

    def test_overflow_clip_margin_resolves_padding_in_its_containing_block(self):
        image = self.render('''<!doctype html><style>body{margin:0}
main{width:100px;margin-left:20px}
section{position:relative;width:40px;height:20px;padding:10%;border:2px solid red;
        overflow:clip;overflow-clip-margin:content-box calc(1px + 1px);overflow-clip-margin:10%}
div{position:absolute;inset:-50px;background:#227755}
</style><main><section><div></div></section></main>''')
        self.assertEqual([image.rgb(x, 15) for x in (29, 30, 73, 74)],
                         [0xFFFFFF, 0x227755, 0x227755, 0xFFFFFF])

    def test_opacity_composites_overlapping_children_as_one_group(self):
        image = self.render('''<!doctype html><style>body{margin:0}
section{position:relative;width:80px;height:40px;opacity:calc(1 / 2)}
div{position:absolute;top:0;left:0;width:40px;height:40px;background:red}
.front{left:20px;background:blue}.nested{left:60px;opacity:50%}
</style><section><div></div><div class="front"></div><div class="nested"></div></section>''')
        self.assertEqual([image.rgb(x, 10) for x in (5, 25, 55, 65, 101)],
                         [0xFF7F7F, 0x7F7FFF, 0x7F7FFF, 0xFFBFBF, 0xFFFFFF])

    def test_root_opacity_blends_the_canvas_background(self):
        image = self.render('''<!doctype html><style>html{background:#bbbbbb;opacity:50%}body{margin:0}
div{width:20px;height:20px;background:black}</style><html><body><div></div></body></html>''')
        self.assertEqual(image.rgb(9, 9), 0x7F7F7F)
        self.assertIn(image.rgb(20, 20), (0xDDDDDD, 0xDEDEDE))

    def test_opacity_keeps_descendant_z_index_in_its_own_group(self):
        page = '''<!doctype html><style>body{margin:0}
section{position:relative;width:40px;height:40px;opacity:ALPHA}
div,aside{position:absolute;inset:0;width:40px;height:40px}
div{z-index:50;background:red}aside{z-index:1;background:#227755}
</style><section><div></div></section><aside></aside>'''
        self.assertEqual(self.render(page.replace('ALPHA', '.9999999')).rgb(10, 10), 0x227755)
        self.assertEqual(self.render(page.replace('ALPHA', 'calc(30% + 60% + 10%)')).rgb(10, 10), 0xFF0000)

    def test_opacity_zero_level_groups_paint_above_normal_flow(self):
        image = self.render('''<!doctype html><style>body{margin:0}a{display:block;width:40px;height:40px}
#front{opacity:.5;background:red} #back{margin-top:-40px;background:blue}
aside{position:absolute;top:0;left:20px;width:20px;height:20px;background:green}
</style><a id="front" href="#front"></a><a id="back" href="#back"></a><aside></aside>''')
        self.assertEqual([image.rgb(x, 10) for x in (10, 25)], [0x80007F, 0x008000])

    def test_opacity_nested_offscreen_groups_do_not_abort_a_frame(self):
        markup = '''<!doctype html><style>body{margin:0}
main{margin-top:2000px} main div{width:1px;height:1px;opacity:.5}
aside{position:fixed;top:0;left:0;width:20px;height:20px;background:#227755}
em{position:fixed;top:465px;left:0;width:20px;height:15px;background:blue}
</style><aside></aside><main><div style="opacity:.5">'''
        # The deep layers are offscreen, but outer opacity still applies to the visible fixed child.
        image = self.render(markup + '<em></em>' + '<div>' * 112 + '</div>' * 112 + '</div></main>')
        self.assertEqual(image.rgb(10, 10), 0x227755)
        self.assertEqual(image.rgb(10, 470), 0x7F7FFF)

    def test_opacity_clamps_large_signed_values_before_they_paint(self):
        image = self.render('''<!doctype html><style>body{margin:0}div{width:20px;height:20px;background:red}
.hidden{opacity:.25;opacity:-1e13}.shown{opacity:0;opacity:999e9999%}
</style><div class="hidden"></div><div class="shown"></div>''')
        self.assertEqual([image.rgb(10, y) for y in (10, 30)], [0xFFFFFF, 0xFF0000])

    def test_display_contents_skips_the_box_but_keeps_selectors_inheritance_and_pseudos(self):
        image = self.render('''<!doctype html><style>body{margin:0} main{width:90px;height:40px;background:#eeeeee}
section{display:contents;color:#227755;position:relative;left:100px;contain:paint;overflow:clip;border:20px solid red}
section::before{content:'';display:block;width:20px;height:10px;background:green}
section > div{height:20px;border-left:30px solid currentColor}
</style><main><section><div></div></section></main>''')
        self.assertEqual([image.rgb(x, y) for x, y in ((10, 5), (10, 15), (30, 15), (100, 15))],
                         [0x008000, 0x227755, 0xEEEEEE, 0xFFFFFF])

    def test_display_contents_promotes_children_to_flex_and_grid_items(self):
        base = '''<!doctype html><style>body{margin:0}main{width:100px;height:20px;gap:10px;grid-template-columns:30px 30px}
section{display:contents;margin-left:100px;transform:translateX(100px)}
div{width:30px;height:20px;background:#227755}.second{background:#225577}
</style>'''
        for display in ('flex', 'grid'):
            with self.subTest(display=display):
                image = self.render(base + f'<main style="display:{display}"><section></section><section><section><div></div></section></section>'
                                    '<section></section><div class="second"></div></main>')
                self.assertEqual([image.rgb(x, 10) for x in (5, 35, 45, 75, 105)],
                                 [0x227755, 0xFFFFFF, 0x225577, 0xFFFFFF, 0xFFFFFF])

    def test_display_contents_blockifies_the_root_and_hides_replaced_elements(self):
        (self.site / "ink.png").write_bytes(square_png())
        image = self.render('''<!doctype html><style>html{display:contents;background:#eeeeee}
body{margin:0} img{display:contents;width:20px;height:20px}div{width:20px;height:20px;background:#227755}
</style><img src="ink.png" alt="not rendered"><div></div>''')
        self.assertEqual([image.rgb(x, 5) for x in (5, 21)], [0x227755, 0xEEEEEE])

    def test_size_containment_sizes_the_box_without_hiding_its_contents(self):
        image = self.render('''<!doctype html><style>body{margin:0}
main{width:80px;contain:size;border:3px solid #227755;min-height:12px}
div{height:80px;width:25px;background:#225577}footer{width:80px;height:20px;background:#775599}
</style><main><div></div></main><footer></footer>''')
        points = ((1, 10), (80, 17), (70, 18), (4, 45), (70, 45))
        self.assertEqual([image.rgb(x, y) for x, y in points],
                         [0x227755, 0x227755, 0x775599, 0x225577, 0xFFFFFF])

    def test_contain_intrinsic_size_applies_only_on_contained_axes(self):
        image = self.render('''<!doctype html><style>body{margin:0}
section{width:fit-content;border:2px solid #227755;contain:inline-size;contain-intrinsic-size:30px 50px}
section div{width:80px;height:20px;background:#225577}
.both{contain:size;margin-top:10px;contain-intrinsic-inline-size:40px;contain-intrinsic-block-size:35px}
</style><section><div></div></section><section class="both"><div></div></section>''')
        points = ((32, 22), (34, 22), (42, 71), (44, 71), (12, 72), (12, 73))
        self.assertEqual([image.rgb(x, y) for x, y in points],
                         [0x227755, 0xFFFFFF, 0x227755, 0xFFFFFF, 0x227755, 0xFFFFFF])

    def test_size_containment_preserves_definite_axes_and_controls_flex_intrinsics(self):
        image = self.render('''<!doctype html><style>body{margin:0}
main{display:flex;width:100px;height:25px}
section{contain:size;contain-intrinsic-size:20px 40px;flex:none;background:#eeeeee}
section span{color:transparent}aside{width:20px;height:25px;background:#227755}
div{contain:size;contain-intrinsic-size:5px 50px;width:30px;height:10px;background:#225577}
</style><main><section><span>Long text</span></section><aside></aside></main><div></div>''')
        points = ((19, 15), (20, 15), (39, 15), (40, 15), (29, 34), (29, 35))
        self.assertEqual([image.rgb(x, y) for x, y in points],
                         [0xEEEEEE, 0x227755, 0x227755, 0xFFFFFF, 0x225577, 0xFFFFFF])

    def test_size_containment_replaces_natural_image_dimensions(self):
        (self.site / "ink.png").write_bytes(square_png())
        image = self.render('''<!doctype html><style>body{margin:0}
img{display:block;contain:size;contain-intrinsic-size:12px 8px;border:2px solid red}
.fixed{width:20px;height:10px}
</style><img src="ink.png"><img class="fixed" src="ink.png">''')
        points = ((13, 9), (14, 9), (16, 9), (21, 21), (22, 21), (24, 21), (5, 26))
        self.assertEqual([image.rgb(x, y) for x, y in points],
                         [0x0898B0, 0xFF0000, 0xFFFFFF, 0x0898B0, 0xFF0000, 0xFFFFFF, 0xFFFFFF])
        inline = self.render('''<!doctype html><style>body{margin:0}
img{contain:inline-size;height:20px}footer{width:20px;height:8px;background:#227755}
</style><div><img src="ink.png"></div><footer></footer>''')
        self.assertEqual([inline.rgb(5, y) for y in (19, 20, 27, 28)],
                         [0xFFFFFF, 0x227755, 0x227755, 0xFFFFFF])

    def test_size_containment_does_not_remove_table_cell_contents(self):
        image = self.render('''<!doctype html><style>body{margin:0}
section{display:table-cell;overflow:hidden;contain:size;contain-intrinsic-size:1px}
div{width:20px;height:20px;background:#227755}
</style><section><div></div></section>''')
        self.assertEqual(image.rgb(10, 10), 0x227755)

    def test_size_contained_inline_image_keeps_its_edges_and_attribute_ratio(self):
        (self.site / "ink.png").write_bytes(square_png())
        image = self.render('''<!doctype html><style>body{margin:0}
section{width:100px}img{contain:size}
.padded{padding:10%;border:2px solid red;background:#227755}
.ratio{width:40px;height:auto}footer{width:50px;height:5px;background:#225577}
</style><section><img class="padded" src="ink.png"></section>
<div><img class="ratio" src="ink.png" width="10" height="5"></div><footer></footer>''')
        points = ((1, 1), (10, 10), (24, 10), (39, 43), (40, 43), (45, 44), (45, 49))
        self.assertEqual([image.rgb(x, y) for x, y in points],
                         [0xFF0000, 0x227755, 0xFFFFFF, 0x0898B0, 0xFFFFFF, 0x225577, 0xFFFFFF])

    def test_containment_establishes_positioning_and_paint_boundaries(self):
        image = self.render('''<!doctype html><style>body{margin:0}
section{width:30px;height:30px;margin-left:40px;contain:layout;background:#eeeeee}
.paint{contain:paint}.absolute{position:absolute;top:10px;left:10px;width:50px;height:10px;background:#227755}
.fixed{position:fixed;top:10px;left:10px;width:50px;height:10px;background:#225577}
</style><section><div class="absolute"></div></section>
<section class="paint"><div class="fixed"></div></section>''')
        points = ((15, 15), (49, 15), (50, 15), (85, 15), (49, 45), (50, 45), (69, 45), (70, 45))
        self.assertEqual([image.rgb(x, y) for x, y in points],
                         [0xFFFFFF, 0xEEEEEE, 0x227755, 0x227755, 0xEEEEEE, 0x225577, 0x225577, 0xFFFFFF])

    def test_layout_containment_isolates_child_z_index(self):
        image = self.render('''<!doctype html><style>body{margin:0}
section{contain:layout;width:30px;height:30px}
section div{position:absolute;inset:0;width:30px;height:30px;background:red;z-index:20}
aside{position:absolute;inset:0;width:30px;height:30px;background:#227755;z-index:1}
</style><section><div></div></section><aside></aside>''')
        self.assertEqual(image.rgb(10, 10), 0x227755)

    def test_paint_containment_does_not_turn_ordinary_inlines_into_containers(self):
        image = self.render('''<!doctype html><style>body{margin:0}
main{position:relative;margin-left:40px;width:80px;height:40px}
span{contain:paint}a{position:absolute;top:10px;left:10px;width:30px;height:15px;background:#227755}
</style><main><span>Inline<a href="#link"></a></span></main>''')
        self.assertEqual(image.rgb(70, 15), 0x227755)
        self.assertEqual(image.rgb(80, 15), 0xFFFFFF)

    def test_table_row_group_display_values_do_not_create_containment_clips(self):
        page = '''<!doctype html><style>body{margin:0}
main{width:80px;height:20px;display:%s;contain:paint;overflow:clip}
div{width:30px;height:30px;background:#227755}
</style><main><div></div></main>'''
        for display in ('table-row-group', 'table-header-group', 'table-footer-group'):
            with self.subTest(display=display):
                self.assertEqual(self.render(page % display).rgb(10, 25), 0x227755)

    def test_overflow_outside_shadow_does_not_use_visible_shadow_budget(self):
        rules = '''<!doctype html><style>body{margin:0}
section{position:absolute;top:0;left:0;width:10px;height:10px;overflow:clip}
i,aside{position:absolute;top:40px;left:40px;width:230px;height:230px;box-shadow:0 0 8px red}
aside{top:140px;left:300px;box-shadow:0 0 8px blue}</style>'''
        visible = '<aside></aside>'
        expected = self.render(rules + visible).rgb(298, 200)
        self.assertLess(expected, 0xFFFFFF)
        actual = self.render(rules + '<section>' + '<i></i>' * 7 + '</section>' + visible)
        self.assertEqual(actual.rgb(298, 200), expected)

    def test_overflow_does_not_clip_table_rows_or_turn_tables_into_scrollers(self):
        markup = '''<!doctype html><style>body{margin:0}table{width:80px}
tr{height:20px}td{padding:0}a{position:relative;top:30px;display:block;width:40px;height:20px;background:#227755}
</style><table style="overflow:%s"><tr style="overflow:%s"><td><a href="#cell"></a></td></tr></table>'''
        for table, row in (('visible', 'hidden'), ('visible', 'clip'), ('auto', 'visible'), ('scroll', 'visible')):
            with self.subTest(table=table, row=row):
                self.assertEqual(self.render(markup % (table, row)).rgb(10, 35), 0x227755)

    def test_clip_rect_applies_to_propagated_canvas_background(self):
        image = self.render('''<!doctype html><style>
html{position:absolute;top:0;left:0;width:100px;height:100px;
     clip:rect(0,20px,20px,0);transform:translate(10px,5px)}
body{margin:0;background:#227755}
</style><body></body>''')
        self.assertEqual([image.rgb(x, y) for x, y in ((9, 5), (10, 5), (29, 24), (30, 24), (10, 25))],
                         [0xFFFFFF, 0x227755, 0x227755, 0xFFFFFF, 0xFFFFFF])

    def test_empty_clip_rect_does_not_use_visible_shadow_budget(self):
        rules = '''<!doctype html><style>body{margin:0}
.hidden{position:absolute;top:0;left:0;width:452px;height:452px;
        clip:rect(0,0,0,0);box-shadow:0 0 12px black}
.visible{position:absolute;top:30px;left:30px;width:20px;height:20px;
         background:#227755;box-shadow:0 0 12px black}
</style>'''
        visible = '<div class="visible"></div>'
        expected = self.render(rules + visible)
        self.assertLess(expected.rgb(28, 40), 0xFFFFFF)
        self.assertEqual(self.render(rules + '<div class="hidden"></div>' * 12 + visible).rgb(28, 40),
                         expected.rgb(28, 40))

    def test_thick_border_leaves_no_image_in_zero_width_content_box(self):
        (self.site / "image.png").write_bytes(square_png())
        image = self.render('''<!doctype html><style>body{margin:0}
img{display:block;box-sizing:border-box;width:80px;height:120px;border:48px solid red}
</style><img src="image.png">''')
        self.assertEqual([image.rgb(x, 55) for x in (0, 47, 48, 95, 96)],
                         [0xFF0000, 0xFF0000, 0xFF0000, 0xFF0000, 0xFFFFFF])

    def test_physical_border_sides_control_paint_and_positioned_geometry(self):
        image = self.render('''<!doctype html><style>body{margin:0}
main{position:relative;width:100px;height:70px;background:#eeeeee;border:solid red;
     border-width:12px 20px 4px 8px;border-color:red #225577 #775599 #227755;
     border-left:1pc #227755;border-left-style:solid;border-right:2px 3px solid red}
main div{position:absolute;inset:0 0 auto;height:10px;background:#445566}
footer{height:10px;background:#223344}
</style><main><div></div></main><footer></footer>''')
        points = ((40, 11), (130, 40), (40, 82), (15, 40), (16, 12), (115, 12), (116, 12), (40, 81), (40, 86))
        self.assertEqual([image.rgb(x, y) for x, y in points],
                         [0xFF0000, 0x225577, 0x775599, 0x227755, 0x445566, 0x445566, 0x225577, 0xEEEEEE, 0x223344])

    def test_border_width_style_and_color_cascade_independently(self):
        image = self.render('''<!doctype html><style>body{margin:0}
@layer base, changes;
@layer base{main{border:6px solid transparent;border-right-color:#775599}}
@layer changes{main{border-color:#227755; border-right-color:revert-layer; border-left-color:transparent; border-bottom-style:none}}
main{width:32px;background:#eeeeee}
div{width:12px;height:10px;border-top:inherit;border-left-width:thick;border-left-style:hidden}
</style><main><div></div></main><footer style="height:10px;background:#225577"></footer>''')
        points = ((12, 3), (12, 9), (12, 12), (5, 9), (37, 17), (41, 17), (12, 22))
        self.assertEqual([image.rgb(x, y) for x, y in points],
                         [0x227755, 0x227755, 0xEEEEEE, 0xEEEEEE, 0xEEEEEE, 0x775599, 0x225577])

    def test_font_metrics_and_text_alignment(self):
        image = self.render('''<style>body { margin:0; }
.sample { font: normal; font-family: sans-serif; font-size: 32px; line-height: 48px; margin:0; text-align:center; }
</style><body><p class="sample">WWWW</p><p class="sample">iiii</p></body>''')
        def text_bounds(y_start):
            xs = [x for x in range(image.width) for y in range(y_start, y_start + 48)
                  if image.rgb(x, y) < 0x808080]
            return min(xs), max(xs)
        wide, thin = text_bounds(0), text_bounds(48)
        self.assertGreater(wide[1] - wide[0], 2 * (thin[1] - thin[0]))
        for left, right in (wide, thin):
            self.assertLess(abs((left + right) / 2 - 320), 3)

    def test_signed_margins_move_boxes_and_collapse_in_normal_flow(self):
        image = self.render('''<!doctype html><style>body{margin:0}div{width:20px}
.a{height:30px;margin-bottom:16px;background:#225577}
.b{height:20px;margin:-10px/**/0 -45px;background:#227755}
.c{height:10px;margin-top:-5px;margin-inline:calc(50% - 300px) auto;background:#775599}
.frame{position:absolute;top:100px;left:30px;width:100px;border-left:2px solid red}
.pull{margin-left:-1px;margin-inline-start:-2%;width:10px;height:10px;background:#223344}
</style><div class="a"></div><div class="b"></div><div class="c"></div>
<section class="frame"><div class="pull"></div></section>''')
        self.assertEqual([image.rgb(x, y) for x, y in ((10, 29), (10, 35), (10, 36), (10, 55), (20, 11), (20, 20), (20, 21), (30, 105))],
                         [0x225577, 0xFFFFFF, 0x227755, 0x227755, 0x775599, 0x775599, 0xFFFFFF, 0x223344])

    def test_leading_margin_chain_keeps_positive_and_negative_extremes(self):
        image = self.render('''<!doctype html><style>body{margin:0}
header{width:20px;height:30px;margin-bottom:20px;background:#225577}
main{margin-top:-10px}section{margin-top:10px}div{width:20px;height:20px;margin-top:-14px;background:#227755}
</style><header></header><main><section><div></div></section></main>''')
        self.assertEqual([image.rgb(10, y) for y in (29, 35, 36, 55, 56)],
                         [0x225577, 0xFFFFFF, 0x227755, 0x227755, 0xFFFFFF])

    def test_generated_content_text_cascade_and_descendant_order(self):
        style = '''<style>body {margin:0; font:20px/30px monospace; color:#123456}
main > a:link::before, .absent {content:"bad"; color:#ff0000; font-style:italic}
#label::before {content:'[' attr(data-prefix) '\\5d '; color:#008000 !important; --ink:blue}
#label::before {content:url(missing.png); color:red}
a::after {content:var(--suffix); --suffix:'!'; font-weight:bold; color:var(--ink)}
a em {color:var(--ink)}
a::before em, :is(a::before) {color:red}
.gone::before {content:'bad'; display:none}
.gone::after {content:'bad'; content:normal !important}
.ghost {display:none}
img::before {content:'bad'}
</style>'''
        actual = self.render(style + '''<main style="--ink:#005580"><a id="label" href="#label"
data-prefix="go&amp;&lt;b&gt;">Hello<em>VOLT</em><span class="ghost">hidden</span></a><span class="gone"></span><img></main>''')
        expected = self.render('''<style>body {margin:0; font:20px/30px monospace; color:#123456}</style>
<main><a href="#label"><span style="color:#008000;font-style:italic">[go&amp;&lt;b&gt;]</span>Hello<em style="color:#005580">VOLT</em><b style="color:#005580">!</b></a></main>''')
        self.assertTrue(actual.pixels == expected.pixels)

    def test_generated_content_block_paint_layers_math_and_csp(self):
        rules = '''<style>body {margin:0}
@layer lower, upper;
@supports selector(::before) and (content:attr(data-label)) {
  @layer upper {section::before {content:""; display:block; width:calc(12px + 8px); height:10px; background:red}}
  @layer lower {#notice::before {background:#ffff00}}
  section:after {content:""; display:block; width:25px; height:12px; background:blue}
}
section div {width:30px; height:15px; background:#008000}
</style>'''
        page = '<section id="notice"><div></div></section>'
        actual = self.render(rules + page)
        self.assertEqual([actual.rgb(5, y) for y in (0, 9, 10, 24, 25, 36, 37)],
                         [0xFF0000, 0xFF0000, 0x008000, 0x008000, 0x0000FF, 0x0000FF, 0xFFFFFF])
        self.assertEqual([actual.rgb(x, 5) for x in (19, 20)], [0xFF0000, 0xFFFFFF])
        baseline = self.render(page)
        blocked = self.render('<meta http-equiv="Content-Security-Policy" content="style-src \'none\'">' + rules + page)
        self.assertTrue(blocked.pixels == baseline.pixels)

    def test_generated_text_limit_keeps_ordinary_content(self):
        payload = "X" * 4094
        image = self.render(f'''<style>body {{margin:0}}
span::before {{content:"{payload}"; display:block; height:2px; color:transparent; background:red}}
div {{height:8px; background:blue}}
</style>''' + "<span></span>" * 65 + "<div></div>")
        self.assertEqual([image.rgb(5, y) for y in (0, 127, 128, 135, 136)],
                         [0xFF0000, 0xFF0000, 0x0000FF, 0x0000FF, 0xFFFFFF])

    def test_font_shorthand_and_light_color_match_longhands(self):
        sample = '<body><p style="margin:0">Proportional text</p></body>'
        shorthand = self.render('''<style>html{background:light-dark(#edf2f7, #162433)}
body {margin:0; padding-top:25vh; font:italic 700 20px/1.5 system-ui, sans-serif}</style>''' + sample)
        longhands = self.render('''<style>html{background:#edf2f7}
body {margin:0; padding-top:120px; font-style:italic; font-weight:700;
font-size:20px; line-height:30px; font-family:system-ui, sans-serif}</style>''' + sample)
        self.assertEqual(shorthand.pixels, longhands.pixels)
        self.assertEqual(shorthand.rgb(12, 12), 0xEDF2F7)
        self.assertTrue(any(shorthand.rgb(x, y) < 0x808080 for x in range(220) for y in range(120, 150)))

    def test_adjacent_sibling_and_attribute_selectors_in_the_cascade(self):
        image = self.render('''<style>
body { margin:0 }
h2, .card { margin:0; height:20px }
.card { background:#334455 }
h2 + .card[DATA-TONE = "blue sky" i] { background:#2266aa }
h2 ~ .card[aria-current] { background:#126633 }
article[data-label="x.#"] { background:#773399 }
article[data-label] { background:#995533 }
#CAPS { background:#aa4433 }
.outer > .branch .card { background:#cc2255 }
article[data-label="hot&cold"] { background:#d89922 }
article[data-label="hot&amp;cold"] { background:#112244 }
</style><h2></h2>\n<article class="card" data-tone="Blue Sky"></article>
<div></div><article class="card" aria-current></article>
<article class="card" id="caps" data-label="x.#"></article>
<section class="outer"><div class="branch"><div class="branch"><p class="card"></p></div></div></section>
<article class="card" data-label="hot&amp;cold"></article>''')
        self.assertEqual([image.rgb(10, y) for y in (30, 50, 70, 90, 110)],
                         [0x2266AA, 0x126633, 0x995533, 0xCC2255, 0xD89922])

    def test_custom_properties_inherit_computed_values_and_follow_the_cascade(self):
        (self.site / 'theme.css').write_text('''
body {margin:0; --ink:#246890; --block:20px; --alias:var(--ink); --Tone:#368057}
article {--ink:#953235; height:var(--block); background:var(--alias)}
article.special {--ink:#516286 !important; background:var(--ink); width:var(--inline-width, 80px)}
article.later {background:var(--ink); background:#745189}
article.reset {--alias:initial; background:var(--alias, var(--missing, #324864))}
article.case {background:var(--tone, var(--Tone)); padding:var(--empty,) 0}
article.fallback {--ink:var(--missing, unset); background:var(--ink)}
@media (min-width:600px) {body {--block:24px}}
''', encoding='utf-8')
        image = self.render('''<link rel="stylesheet" href="theme.css">
<article></article><article class="special" style="--ink:#a31919; --inline-width:120px"></article>
<article class="later"></article><article class="reset"></article><article class="case"></article>
<article class="fallback"></article>''')
        self.assertEqual([image.rgb(5, y) for y in (0, 23, 24, 48, 72, 96, 119, 120, 143, 144)],
                         [0x246890, 0x246890, 0x516286, 0x745189, 0x324864, 0x368057, 0x368057,
                          0x246890, 0x246890, 0xFFFFFF])
        self.assertEqual([image.rgb(x, 30) for x in (100, 119, 120)], [0x516286, 0x516286, 0xFFFFFF])

    def test_cascade_layers_across_linked_and_embedded_sheets(self):
        (self.site / 'theme.css').write_text('''
@layer theme { #normal { background:red } #important { background:#335588 !important } }
@layer base { #nested { background:red } }
@layer { #anonymous { background:red } }
''', encoding='utf-8')
        image = self.render('''<style>@layer theme, base, components; @layer components.inner, components.outer;</style>
<link rel="stylesheet" href="theme.css">
<style>
body { margin:0 } article { height:16px }
@layer base { .normal { background:#227755 } .important { background:red!important } }
@supports (display:grid) { @layer components { @layer outer { .nested { background:#884477 } } } }
@layer components.inner { #nested { background:red } }
@layer { .anonymous { background:#116688 } }
article.unlayered { background:#775522 }
@layer components { #unlayered { background:red } }
#important { background:red!important }
</style><article id="normal" class="normal"></article><article id="important" class="important"></article>
<article id="nested" class="nested"></article><article id="anonymous" class="anonymous"></article>
<article id="unlayered" class="unlayered"></article>''')
        self.assertEqual([image.rgb(10, y) for y in (8, 24, 40, 56, 72)],
                         [0x227755, 0x335588, 0x884477, 0x116688, 0x775522])

    def test_cascade_layers_respect_csp_for_stylesheets_and_imports(self):
        seen = []
        documents = {
            '/': ('text/html', b'<style>@layer theme;</style><link rel="stylesheet" href="allowed.css">'
                  b'<body style="background:blue">'),
            '/allowed.css': ('text/css', b'@layer base,theme; @import url("extra.css") layer(theme);'
                             b'@layer base { body { background:red } }'),
            '/extra.css': ('text/css', b'body { background:#227755 }'),
        }

        class Handler(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                seen.append(self.path)
                if self.path not in documents:
                    self.send_error(404)
                    return
                mime, body = documents[self.path]
                self.send_response(200)
                self.send_header('Content-Type', mime)
                self.send_header('Content-Length', str(len(body)))
                if self.path == '/':
                    self.send_header('Content-Security-Policy', "default-src 'none'; style-src 'self'")
                self.end_headers()
                self.wfile.write(body)

            def log_message(self, *_):
                pass

        with http.server.HTTPServer(('127.0.0.1', 0), Handler) as server, self.running(server):
            image = self.render(f'http://127.0.0.1:{server.server_port}/')
        self.assertEqual(image.rgb(100, 100), 0x227755)
        self.assertEqual(seen, ['/', '/allowed.css', '/extra.css'])

    def test_custom_property_cycles_invalid_values_and_token_boundaries(self):
        image = self.render('''<style>body {margin:0; --yes:#338899}
article {height:20px; background:#b3393a}
.cycle {--a:var(--yes, var(--b)); --b:var(--a); background:var(/* cycle */ --a, #3467aa)}
.invalid {background:var(--unknown); width:100px}
.bad-value {--wrong:12px; background:var(--wrong, #3467aa)}
.token {--n:40; width:var(--n)px; --components:34, /* green */ 85, 51; background:rgb(var(--components))}
.empty {--given: ; background:var(--given, #3467aa)}
.branch-cycle {--x:var(--y) var(--z); --y:var(--x); --z:var(--x, #112233);
               background:var(--z, #3467aa)}
.syntax {--keep:#368057; --keep:var(no-prefix); --keep:var(--yes, var(no-prefix));
         background:var(--keep); background:var(no-prefix)}
.bad-token {--keep:#368057; --keep:red !unused; --keep:red ]; background:var(--keep)}
</style><article class="cycle"></article><article class="invalid"></article>
<article class="bad-value"></article><article class="token"></article><article class="empty"></article>
<article class="branch-cycle"></article><article class="syntax"></article><article class="bad-token"></article>''')
        self.assertEqual([image.rgb(50, y) for y in (10, 30, 50, 70, 90, 110, 130, 150)],
                         [0x3467AA, 0xFFFFFF, 0xFFFFFF, 0x225533, 0xFFFFFF, 0x3467AA, 0x368057, 0x368057])
        self.assertEqual(image.rgb(500, 70), 0x225533)

    def test_css_wide_keywords_work_directly_and_through_var_fallbacks(self):
        source = '''<style>body {margin:0; color:#226644; font:20px/24px sans-serif}
section {background:#dce8ef; width:160px} section article {height:24px; width:80px; color:#992211}
.first {background:inherit; color:var(--missing, initial); width:inherit}
.second {background:initial; color:unset; width:initial}
.third {background:var(--missing, inherit); color:inherit; width:var(--missing, inherit)}
</style><section><article class="first">One</article><article class="second">Two</article>
<article class="third">Three</article></section>'''
        expected = '''<style>body {margin:0; color:#226644; font:20px/24px sans-serif}
section {background:#dce8ef; width:160px} section article {height:24px}
.first {background:#dce8ef; color:black; width:160px}
.second {color:#226644; width:auto}
.third {background:#dce8ef; color:#226644; width:160px}
</style><section><article class="first">One</article><article class="second">Two</article>
<article class="third">Three</article></section>'''
        self.assertEqual(self.render(source).pixels, self.render(expected).pixels)

    def test_structural_pseudo_classes_and_attribute_operators(self):
        image = self.render('''<style>
:root {background:#edf2f7} body {margin:0}
html:first-of-type > body:only-of-type {--root-ink:#2266aa}
article {height:16px; background:#252525}
article:first-child[data-path^="/api/"] {background:var(--root-ink)}
article:nth-child(2n + 2)[class~="note"] {background:#227755}
article:nth-last-child(2)[data-file$=".png" i][data-blob*="hot & cold"] {background:#aa5511}
article:last-child[lang|="pt"] {background:#775599}
aside > article:only-child:empty {background:#345678}
aside.filled > article:empty {background:#ff0000}
main article:nth-of-type(-n + 2):nth-last-of-type(2) {background:#aa5511}
main article:first-of-type {background:#2266aa}
main article:last-of-type {background:#227755}
</style><section>\n<!-- not an element --><article data-path="/api/one"></article>
<article class="main note wide"></article><article data-file="Logo.PNG" data-blob="x hot &amp; cold y"></article>
<article lang="pt-BR"></article></section><aside><article><!-- empty --></article></aside>
<aside class="filled"><article>text</article></aside>
<main><div></div><article></article><div></div><ARTICLE></ARTICLE><span></span><article></article></main>''')
        self.assertEqual([image.rgb(120, y) for y in (8, 24, 40, 56, 72, 88, 104, 120, 136, 152)],
                         [0x2266AA, 0x227755, 0xAA5511, 0x775599, 0x345678, 0x252525,
                          0x2266AA, 0xAA5511, 0x227755, 0xEDF2F7])

    def test_functional_selectors_use_the_right_specificity(self):
        image = self.render('''<style>
body {margin:0} article {height:16px; background:#252525}
article.tint {background:#368057}
:where(#not-here, article.soft) {background:#992211}
article:is(.strong, #not-here) {background:#3467aa}
article:not(.ignore, #not-here).third {background:#775599}
article:is(:unimplemented-pseudo, :not(.ignore).forgiving) {background:#aa5511}
article:not(:unimplemented-pseudo) {background:#ff0000}
article:is(.invalid-arm, #unused.123) {background:#ff0000}
article.invalid-arm {background:#368057}
</style><article class="tint soft"></article><article class="tint strong"></article>
<article class="third"></article><article class="forgiving"></article><article class="third ignore"></article>
<article class="invalid-arm"></article>''')
        self.assertEqual([image.rgb(25, y) for y in (8, 24, 40, 56, 72, 88)],
                         [0x368057, 0x3467AA, 0x775599, 0xAA5511, 0x252525, 0x368057])

    def test_rollback_resolves_prior_origins_layers_and_individual_longhands(self):
        image = self.render('''<style>body{margin:0;color:#557733}article{height:16px;width:50px;background:red}
@layer base, middle, top;
@layer base {
  .important {background:#225577}
  .chain {background:#336688;padding:2px}
  .everything {background:#227755;height:16px;width:50px}
}
@layer middle {
  .important {background:red!important;background:revert-layer!important}
  .chain {background:red;background:revert-layer;padding-left:16px}
}
@layer top {
  .important {background:red!important}
  .chain {background:red;background:var(--undefined, revert-layer);padding:0;padding:revert-layer}
  .everything {color:red;background:red;all:revert-layer}
}
article.important, article.chain, article.everything {background:revert-layer}
article.inline {background:#775599!important}
article.origin {height:16px;color:red;color:revert!important;border:1px solid currentcolor}
.origin{animation:ink 0s forwards}@keyframes ink{to{color:blue}}
@supports (margin:revert-layer) and (all:initial){.support{background:#884499}}
</style><article class="important"></article><article class="chain"></article>
<article class="everything"></article><article class="inline" style="background:red!important;background:revert-layer!important"></article>
<article class="origin"></article><article class="support"></article>''')
        self.assertEqual([image.rgb(25, y) for y in (8, 24, 44, 60, 95)],
                         [0x225577, 0x336688, 0x227755, 0x775599, 0x884499])
        self.assertEqual(image.rgb(0, 82), 0x557733)
        self.assertEqual([image.rgb(x, 24) for x in (66, 67, 68)], [0x336688, 0x336688, 0xFFFFFF])

    def test_rollback_handles_custom_property_dependencies_and_pseudo_content(self):
        image = self.render('''<style>body{margin:0;--inherited:#557733}article{height:16px;width:50px}
@layer base, middle, top;
@layer base {
  article {--surface:#225577;--inherited:#884499}
  .resolved::before, .reset::before {content:'';display:block;height:16px;background:#227755}
}
@layer middle {
  .resolved {--surface:red;--surface:revert-layer}
  .resolved::before {content:normal;content:revert-layer}
}
@layer top {
  .resolved {--surface:var(--missing,/**/revert-layer/**/);--linked:var(--surface)}
  .resolved::before {content:var(--missing,/**/revert-layer/**/)}
  .reset::before {all:initial;display:block;height:16px;background:red}
}
.resolved {background:var(--linked)}
.reset {--inherited:red;--inherited:revert;background:var(--inherited)}
.inline {--surface:#775599!important;background:var(--surface)}
article.origin {--inherited:red;--inherited:var(--missing,revert);background:var(--inherited)}
</style><article class="resolved"></article><article class="reset"></article>
<article class="inline" style="--surface:red!important;--surface:revert-layer!important"></article>
<article class="origin"></article>''')
        self.assertEqual([image.rgb(25, y) for y in (8, 24, 40, 56)],
                         [0x227755, 0x557733, 0x775599, 0x557733])
        without_pseudo = self.render('''<style>body{margin:0}@layer base{div{--tone:#225577}}
div{width:40px;height:20px;--tone:var(--missing,revert-layer);--linked:var(--tone);background:var(--linked)}</style><div></div>''')
        self.assertEqual(without_pseudo.rgb(5, 5), 0x225577)

    def test_rollback_scan_does_not_join_independent_stylesheets(self):
        image = self.render('''<!doctype html><style>body{margin:0}/*</style>
<style>@layer base{div{background:#227755}} div{width:20px;height:20px;background:red;background:revert-layer}</style><div></div>''')
        self.assertEqual(image.rgb(5, 5), 0x227755)

    def test_all_inherit_applies_to_noninherited_properties_but_not_custom_properties(self):
        image = self.render('''<!doctype html><style>body{margin:0}
main{width:40px;height:20px;--paper:red}
main span{--paper:#227755;all:inherit;background:var(--paper)}
</style><main><span></span></main>''')
        self.assertEqual([image.rgb(x, y) for x, y in ((39, 19), (40, 19), (39, 20))],
                         [0x227755, 0xFFFFFF, 0xFFFFFF])

    def test_revert_discards_image_dimension_hints_but_revert_layer_keeps_them(self):
        (self.site / "natural.png").write_bytes(square_png())
        image = self.render('''<!doctype html><style>body{margin:0}section{height:40px}
@layer base { .natural {width:revert;height:revert} }
.hints{width:revert-layer;height:revert-layer} .block{display:block}
</style><section><img class="natural" src="natural.png" width="44" height="33"></section>
<section><img class="hints" src="natural.png" width="44" height="33"></section>
<section><img class="block" src="natural.png" width="44" height="33" style="all:revert;display:block"></section>''')
        self.assertEqual([image.rgb(x, y) for x, y in ((3, 3), (4, 3), (3, 4), (43, 72), (44, 72), (43, 73), (3, 83), (4, 83))],
                         [0x0898B0, 0xFFFFFF, 0xFFFFFF, 0x0898B0, 0xFFFFFF, 0xFFFFFF, 0x0898B0, 0xFFFFFF])

    def test_generated_content_expands_only_candidates_eligible_to_win(self):
        declarations = 'content:var(--long);' * 110
        css = ('''<!doctype html><style>body{margin:0}div{--long:'LONG'}
.target::before{display:block;width:20px;height:20px;background:#227755;
DECLARATIONS content:var(--missing,'')} EXTRA
</style><div class="target"></div>''').replace('LONG', 'a' * 3000).replace('DECLARATIONS', declarations)
        for extra in ('/* revert */', '.unused {margin:revert}'):
            with self.subTest(extra=extra):
                self.assertEqual(self.render(css.replace('EXTRA', extra)).rgb(5, 5), 0x227755)

    def test_independent_variable_rollbacks_do_not_exhaust_other_values(self):
        rollbacks = ''.join(f'--tone{i}:var(--missing,revert-layer);' for i in range(160))
        previous = ''.join(f'--tone{i}:#227755;' for i in range(160))
        image = self.render('''<!doctype html><style>body{margin:0}@layer base{div{'''+previous+'''}}
div{'''+rollbacks+'''--accent:#225577;width:20px;height:20px;background:var(--accent);border:2px solid var(--tone159)}</style><div></div>''')
        self.assertEqual([image.rgb(0, 0), image.rgb(5, 5)], [0x227755, 0x225577])

    def test_variable_rollback_rebuilds_cycles_for_changed_expressions(self):
        image = self.render('''<!doctype html><style>body{margin:0}
@layer lower{div{--tone:var(--link)}}
div{--tone:var(--missing,revert-layer);--link:var(--tone);--safe:#225577;
width:20px;height:20px;background:var(--link,#227755);border:2px solid var(--safe)}
</style><div></div>''')
        self.assertEqual([image.rgb(0, 0), image.rgb(5, 5)], [0x225577, 0x227755])

    def test_first_block_margin_collapses_through_ancestors_but_not_padding(self):
        image = self.render('''<style>body{margin:0}
header{height:10px;margin-bottom:14px}
main{margin-top:8px;background:#aa5511}
main section{margin-top:20px}
main div{margin-top:24px;height:20px;width:20px;background:#227755}
aside{margin-top:6px;padding-top:2px;background:#eeeeee}
aside div{margin-top:12px;height:14px;width:20px;background:#225577}
</style><header></header><main><section><div></div></section></main><aside><div></div></aside>''')
        self.assertEqual([image.rgb(5, y) for y in (33, 34, 53, 54, 59, 60, 73, 74, 87, 88)],
                         [0xFFFFFF, 0x227755, 0x227755, 0xFFFFFF, 0xFFFFFF,
                          0xEEEEEE, 0xEEEEEE, 0x225577, 0x225577, 0xFFFFFF])
        self.assertEqual([image.rgb(25, y) for y in (33, 34, 53, 54)],
                         [0xFFFFFF, 0xAA5511, 0xAA5511, 0xFFFFFF])

    def test_margin_collapse_respects_independent_formatting_contexts(self):
        image = self.render('''<!doctype html><style>body{margin:0}
section,.caption{background:#eeeeee} .child{margin-top:10px;height:10px;width:20px;background:#227755}
.auto{overflow:auto} .context{display:flow-root} .contained{contain:style layout}
.float-case{height:20px} .float{float:left} .clip{overflow:clip} .clip .child{background:#225577}
</style><section class="auto"><div class="child"></div></section>
<section class="context"><div class="child"></div></section>
<section class="contained"><div class="child"></div></section>
<table><caption class="caption" style="width:640px"><div class="child"></div></caption></table>
<section class="float-case"><div class="child float"></div></section>
<section class="clip"><div class="child"></div></section>''')
        self.assertEqual([image.rgb(5, y) for y in (5, 15, 25, 35, 45, 55, 65, 75, 85, 95, 105, 115)],
                         [0xEEEEEE, 0x227755, 0xEEEEEE, 0x227755, 0xEEEEEE, 0x227755,
                          0xEEEEEE, 0x227755, 0xEEEEEE, 0x227755, 0xFFFFFF, 0x225577])

    def test_margin_collapse_respects_body_overflow_propagation_and_generated_first_box(self):
        template = '''<!doctype html><style>html{{{root}}}body{{margin:10px 0 0;overflow:auto;background:#eeeeee;{body}}}
body::before{{content:'';display:block;margin-top:20px;height:10px;width:20px;background:#227755}}
</style><body></body>'''
        for root, body, y in (('', '', 20), ('overflow:hidden', '', 30), ('', 'contain:layout', 30)):
            with self.subTest(root=root, body=body):
                image = self.render(template.format(root=root, body=body))
                self.assertNotEqual(image.rgb(5, y - 1), 0x227755)
                self.assertEqual(image.rgb(5, y), 0x227755)

    def test_generated_content_matches_complex_functional_selectors(self):
        markup = '<main><div id="first"></div><div id="second"></div><div id="third"></div></main>'
        common = '''<style>body{margin:0;font:16px/20px monospace} main > div {min-height:20px}</style>'''
        source = '''<style>
:is(#first, #absent) + :is(main > :is(#second, #third))::before {content:'prefix';color:#227755}
:where(#second + div, #absent ~ div):not(#first > div)::after {content:'suffix';color:#3467aa}
</style>'''
        reference = '''<style>#second::before{content:'prefix';color:#227755}
#third::after{content:'suffix';color:#3467aa}</style>'''
        self.assertTrue(self.render(common + source + markup).pixels == self.render(common + reference + markup).pixels)

    def test_has_matches_relative_selectors_without_leaving_its_anchor(self):
        image = self.render('''<style>body{margin:0} article{height:16px;background:#252525}
article.child:has(>/* child */ .target, #unused){background:#227755}
article.child.special{background:red}
article.deep:has(> .wrap .target){background:#3467aa}
article.adjacent:has(+ .marker > .target){background:#775599}
article.following:has(~ .marker .target){background:#aa5511}
article.bad:has(> .target, :unknown), article.bad:has(> .target:has(*)),
article.bad:has(> .target::before), article.bad:has(> .wrap + .marker){background:red}
@supports selector(article:has(> .target)) {article.query{background:#118855}}
@supports selector(article:has(.target, :unknown)) {article.query{background:red}}
article.forgiving:has(:is(:has(*), > .target, .target)){background:#335577}
article.forgiving:has(:is(:has(*)), > .valid){background:#664488}
.marker, .target, .wrap {height:0}
</style><article class="child special"><i class="target"></i></article>
<article class="deep"><span class="wrap"><i class="target"></i></span></article>
<article class="adjacent"></article> <!-- text between siblings --> <div class="marker"><i class="target"></i></div>
<article class="following"></article><article class="bad"><div class="wrap"></div><i class="target"></i></article>
<div class="marker"><i class="target"></i></div><article class="query"></article>
<article class="forgiving"><i class="target"></i></article>
<article class="forgiving"><span><em></em></span></article>
<article class="forgiving"><i class="valid"></i></article>''')
        self.assertEqual([image.rgb(40, y) for y in (8, 24, 40, 56, 72, 88, 104, 120, 136)],
                         [0x227755, 0x3467AA, 0x775599, 0xAA5511, 0x252525, 0x118855, 0x335577, 0x252525, 0x664488])

    def test_selector_lists_reject_invalid_arms_and_ignore_comment_tokens(self):
        image = self.render('''<style>body{margin:0}article{height:16px;background:#333}
section:has(.pick, :has(*)), #invalid{background:red}
section:nth-child(1 of ::before), #invalid{background:red}
article:has(>/* .fake #id */ .pick){background:red}
article:has(> .pick/**/){background:#225577}
/* leading */ article/* attached */:is(.ok, :unknown)/**/ {background:#336688}
article:nth-child(1 of/* #fake */ .last){background:red}
article:nth-child(1 of .last/**/){background:#227755}
</style><article id="invalid"></article><article><i class="pick"></i></article>
<article class="ok"></article><article class="last"></article>''')
        self.assertEqual([image.rgb(25, y) for y in (8, 24, 40, 56)],
                         [0x333333, 0x225577, 0x336688, 0x227755])

    def test_relational_selectors_keep_later_arms_and_filter_large_sibling_groups(self):
        page = '''<style>body{margin:0}article{height:16px;background:#333}
article:has(.absent, > .pick){background:#225577}
article:not(:has(.absent, > .pick)){background:red}
article p{display:none} p:nth-child(1 of .pick){height:16px;background:#227755}
</style><article><p class="pick"></p>''' + "<p></p>" * 4500 + "</article>"
        page += '''<section><p></p>''' + "<p></p>" * 1100 + '''<p class="pick" id="target"></p></section>
<style>section p{height:0;margin:0}section p.pick{height:16px;background:red}
section p:nth-child(1 of p.pick){background:#227755}</style>'''
        image = self.render(page)
        self.assertEqual([image.rgb(25, y) for y in (8, 24)], [0x225577, 0x227755])

    def test_lang_inherits_and_matches_ranges_without_crossing_singletons(self):
        image = self.render(r'''<!doctype html><html lang="fr-Latn-CA"><style>
body{margin:0}div{height:16px;background:#333}
#inherit:lang(fr-CA){background:#225577}
#empty:lang(""){background:#336688}
#empty:lang("*"){background:red}
#range:lang(de, \*-ca){background:#227755}
#range:lang(de, 0, fr){background:red}
#stop:lang(fr-CA){background:red}
#stop:lang(fr-x){background:#775599}
#alias:lang(iw){background:#aa5511}
#legacy:lang("*-gb"){background:#884499}
#legacy:lang(oed){background:red}
#extlang:lang("zh-hak"){background:#337755}
#broken:lang(fr){background:red}
@supports selector(div:lang("fr-CA", en)){#query{background:#3467aa}}
@supports selector(div:lang(fr,)){#query{background:red}}
#grandfathered:lang(jbo){background:#286644}
#grandfathered:lang(art){background:red}
</style><div id="inherit"></div><section lang=""><div id="empty"></div></section>
<div id="range" lang="FR-Latn-C&#65;"></div><div id="stop" lang="fr-x-CA"></div>
<div id="alias" lang="he"></div><section lang="en-GB-oed"><div id="legacy"></div></section>
<div id="extlang" lang="hak-CN"></div><div id="broken" lang="fr-ninechars"></div><div id="query"></div>
<div id="grandfathered" lang="art-lojban"></div>''')
        self.assertEqual([image.rgb(25, y) for y in range(8, 160, 16)],
                         [0x225577, 0x336688, 0x227755, 0x775599, 0xAA5511,
                          0x884499, 0x337755, 0x333333, 0x3467AA, 0x286644])

    def test_structural_selectors_index_large_sibling_groups(self):
        page = '''<style>body{margin:0}article{height:16px;background:#952244}
section article:nth-child(9002):nth-of-type(9001):nth-last-of-type(2) {background:#227755}
footer{height:480px}</style><section><span></span>'''
        page += '<article></article>' * 9000 + '<article id="tail"></article><article></article></section><footer></footer>'
        image = self.render(page, '#tail')
        self.assertEqual([image.rgb(40, y) for y in (0, 15, 16, 31, 32)],
                         [0x227755, 0x227755, 0x952244, 0x952244, 0xFFFFFF])

    def test_nth_child_filters_siblings_and_uses_the_list_specificity(self):
        image = self.render('''<style>body{margin:0} article{height:16px;background:#252525}
article:nth-child(2 of.pick, #absent){background:#227755}
article.pick.special{background:red}
article:nth-last-child(1 of/* keep the selector */ section > .pick){background:#3467aa}
article:nth-child(1 of .pick, :unknown), article:nth-of-type(1 of .pick),
article:nth-child(1 of), article:nth-child(1of .pick){background:red}
@supports selector(article:nth-child(1 of .pick)) {
  article:first-child:not(.pick){background:#aa5511}
}
</style><section><article></article><article class="pick"></article>
<article></article> <!-- not a sibling element --> <article class="pick special"></article>
<article class="pick"></article><article></article></section>''')
        self.assertEqual([image.rgb(40, y) for y in (8, 24, 40, 56, 72, 88)],
                         [0xAA5511, 0x252525, 0x252525, 0x227755, 0x3467AA, 0x252525])

    def test_media_ranges_use_both_viewport_axes(self):
        (self.site / "screen.css").write_text("#linked{background:#225577}", encoding="utf-8")
        image = self.render('''<link rel="stylesheet" href="screen.css" media="(orientation: landscape) and (height >= 480px)">
<style>body{margin:0}div{height:16px;background:#333333}
@media (400px < width <= 640px) and (height:480px) {#range{background:#226655}}
@media only screen and (width >= 640px) and (max-height:480px) {#only{background:#335588}}
@media (orientation:landscape) { @media (min-height:480px) {#nested{background:#775599}} }
@media (height > 479.5px) and (640px <= width) {#decimal{background:#aa5511}}
@media (height > 480px) {div{background:red}}
@media (width < 640px) {div{background:red}}
@media (640px <= width > 500px) {div{background:red}}
@media (orientation:portrait) {div{background:red}}
@media print {div{background:red}}
@media{#empty{background:#338844}}
@media not print {#negated{background:#884499}}
@media not screen {div{background:red}}
@media not and {div{background:red}}
</style><div id="range"></div><div id="only"></div><div id="nested"></div><div id="decimal"></div><div id="linked"></div><div id="empty"></div><div id="negated"></div>''')
        self.assertEqual([image.rgb(25, y) for y in (8, 24, 40, 56, 72, 88, 104)],
                         [0x226655, 0x335588, 0x775599, 0xAA5511, 0x225577, 0x338844, 0x884499])

    def test_media_queries_compose_alternatives_negation_and_nested_conditions(self):
        (self.site / 'query.css').write_text('.linked{background:#225577}', encoding='utf-8')
        (self.site / 'imported.css').write_text('.imported{background:#775599}', encoding='utf-8')
        image = self.render('''<!doctype html><style>
@import 'imported.css' screen and (width < 1px), (height >= 480px);
body{margin:0} div{width:20px;height:20px;background:#d07040}
@media (width < 1px), bogus and (width >= 10px), (orientation:landscape) {
  @media ((height < 1px) or (height >= 480px)) and (not (height > 480px)) {
    .alternative{background:#227755}
  }
}
@media not screen and (width < 1px) { .legacy{background:#3467aa} }
@media not (unknown-voltage:1) { .unknown{background:red} }
@media (width > 1px) and (height > 1px) or (width > 0px) { .mixed{background:red} }
@media only (width > 1px), not and, not layer { .invalid{background:red} }
@media (width 5px) or (width > 1px) { .syntax{background:#368057} }
@media (width:40em) and (height:12.7cm) and (max-width:40000in) { .units{background:#296755} }
@media (width > 40rem) or (height < 5in) { .units{background:red} }
@media (aspect-ratio:4/3) and (max-aspect-ratio:1.35) and (min-width:-1px) and (not (max-height:-1px)) and ((color) and (not (monochrome))) { .ratio{background:#554488} }
@media (aspect-ratio > 4/3) or (aspect-ratio < 4/3) { .ratio{background:red} }
</style><link rel="stylesheet" href="query.css" media="print, (width >= 640px)">
<style>:root{font-size:30px}</style>
<div class="alternative"></div><div class="legacy"></div><div class="unknown"></div>
<div class="mixed"></div><div class="invalid"></div><div class="syntax"></div>
<div class="imported"></div><div class="linked"></div><div class="units"></div><div class="ratio"></div>''')
        self.assertEqual([image.rgb(5, y) for y in range(10, 191, 20)],
                         [0x227755, 0x3467AA, 0xD07040, 0xD07040, 0xD07040, 0x368057, 0x775599, 0x225577, 0x296755, 0x554488])

    def test_media_queries_recover_invalid_arms_and_preserve_ratio_values(self):
        deep = '(' * 12 + '(width)' + ')' * 12
        image = self.render('''<!doctype html><style>body{margin:0}div{width:20px;height:20px;background:#d07040}
@media screen, DEEP { .either{background:#227755} }
@media (orientation) and (aspect-ratio:4000000/3000000) and (max-aspect-ratio:-0/0) { .ratio{background:#225577} }
@media not print and (width:640px]) { .ratio{background:red} }
@media not (DEEP) { .sibling{background:red!important} }
.sibling{background:#775599}
</style><div class="either"></div><div class="ratio"></div><div class="sibling"></div>'''.replace('DEEP', deep))
        self.assertEqual([image.rgb(5, y) for y in (10, 30, 50)], [0x227755, 0x225577, 0x775599])

    def test_unused_media_conditions_do_not_exhaust_later_styles(self):
        clause = ' and '.join(['(width)'] * 8)
        # The final rule needs more than the one slot left by 273 eight-term conditions.
        common = 'body{margin:0}div{width:20px;height:20px;background:red}@media (width) and (height){div{background:#227755}}'
        inputs = {
            'non-stylesheet links': f'<link rel="preload" media="{clause}">' * 280 + '<style>' + common + '</style>',
            'failed imports': '<style>' + (f'@import "missing.css" {clause};' * 280) + common + '</style>',
            'empty groups': '<style>' + ('@media (width) and (height) {}' * 1400) + common + '</style>',
        }
        for name, markup in inputs.items():
            with self.subTest(name=name):
                self.assertEqual(self.render('<!doctype html>' + markup + '<div></div>').rgb(5, 5), 0x227755)

    def test_supports_conditions_use_the_renderer_and_nest_with_media(self):
        image = self.render('''<style>
body {margin:0} article {height:16px; background:#252525}
@supports (display: grid) /* note */ and (color: rgb(34, 85, 51)) {.first {background:#225533}}
@supports (display: unknown) or selector(article:nth-child(2)) {.second {background:#3467aa}}
@supports not (display: grid) {.first {background:#ff0000}}
@supports not selector(article:unknowable) {.third {background:#aa5511}}
@supports selector(article:is(.third, :unknowable)) {.third {background:#ff0000}}
@supports selector(.123) {.third {background:#ff0000}}
@supports (display:unknown) and (width:1px) or (display:flex) {.third {background:#ff0000}}
@media screen and (min-width:600px) {
  @supports ((display:flex) or (display:grid)) and (gap:2px) {
    @media (max-width:650px) {.last {background:#775599}}
    @media (min-width:700px) {.last {background:#ff0000}}
  }
}
@media (min-width:600px)and(max-width:650px) {.last {background:#ff0000}}
@supports (color:blue; display:block) {.first {background:#ff0000}}
</style><article class="first"></article><article class="second"></article>
<article class="third"></article><article class="last"></article>''')
        self.assertEqual([image.rgb(25, y) for y in (8, 24, 40, 56)],
                         [0x225533, 0x3467AA, 0xAA5511, 0x775599])

    def test_conditional_group_recovery_keeps_following_rules(self):
        image = self.render('''<style>body{margin:0}
article{height:24px;background:#252525}
@supports (display:grid) { article }
@media all { @supports (display:flex) { @unknown incomplete } }
article {background:#227755}
</style><article></article>''')
        self.assertEqual(image.rgb(25, 12), 0x227755)

    def test_variable_limits_and_malformed_tokens_preserve_unrelated_styles(self):
        chain = ';'.join(f'--chain{i}:var(--chain{i + 1})' for i in range(35))
        image = self.render('''<style>body{margin:0}
article{height:20px;background:#3467aa}
.long{''' + chain + ''';--chain35:#123456;--tone:#227755!important/**/;--tone:#ff0000;
      background:var(--tone, #ff0000);border:var(--chain0, none)}
.token{background:#var(--tone,red);color:red}
</style><article class="long"></article><article class="token"></article>''')
        self.assertEqual([image.rgb(25, y) for y in (8, 28)], [0x227755, 0x3467AA])

    def test_logical_box_properties_share_the_physical_cascade(self):
        source = '''<style>body {margin:0; --space:8px}
main {inline-size:200px; max-inline-size:160px; margin-inline:auto; margin-block:4px 6px;
      padding-inline:var(--space) 12px; padding-left:16px; padding-block:6px 10px;
      padding-block-end:12px !important; background:#3467aa}
article {block-size:8px; min-block-size:20px; max-block-size:16px;
         margin-inline-start:2px; margin-block-start:3px; background:#227755}
footer {height:12px; background:#775599}
</style><main style="padding-bottom:20px"><article></article></main><footer></footer>'''
        expected = '''<style>body {margin:0} main {width:200px; max-width:160px;
margin:4px auto 6px; padding:6px 12px 12px 16px; background:#3467aa}
article {height:8px; min-height:20px; max-height:16px; margin:3px 0 0 2px; background:#227755}
footer {height:12px; background:#775599}</style><main><article></article></main><footer></footer>'''
        self.assertTrue(self.render(source).pixels == self.render(expected).pixels)

    def test_absolute_units_share_conversions_in_lengths_math_and_media(self):
        image = self.render('''<!doctype html><style>body{margin:0}
div{height:10px;width:1px;background:red}
.direct{width:2.54cm;background:#227755}
.math{width:calc(1in + 6pt - 1pc);background:#225577}
.submm{width:calc(25.4mm + 101.6Q);background:#775599}
.round{width:0.016in;background:#446633}
@media (width >= 6in) { .wide{width:1pc;background:#368057} }
.signed{width:+1e0in;background:#336688}
.zero{max-width:-0e41px;width:1in}
.invalid{width:18px;width:1.cm;background:#884499}
</style><div class="direct"></div><div class="math"></div><div class="submm"></div>
<div class="round"></div><div class="wide"></div><div class="signed"></div>
<div class="zero"></div><div class="invalid"></div>''')
        for width, y, color in ((96, 5, 0x227755), (88, 15, 0x225577), (192, 25, 0x775599),
                                (2, 35, 0x446633), (16, 45, 0x368057), (96, 55, 0x336688), (18, 75, 0x884499)):
            with self.subTest(width=width, y=y):
                self.assertEqual([image.rgb(width - 1, y), image.rgb(width, y)], [color, 0xFFFFFF])
        self.assertEqual(image.rgb(0, 65), 0xFFFFFF)
        wide = self.render('''<!doctype html><style>body{margin:0}main{width:10px}
div{width:12px;width:4096.5%;height:10px;background:#227755}
</style><main><div></div></main>''')
        self.assertEqual([wide.rgb(x, 5) for x in (408, 409)], [0x227755, 0xFFFFFF])

    def test_text_indent_applies_to_formatted_lines_and_inherits(self):
        (self.site / "ink.png").write_bytes(square_png())
        image = self.render('''<!doctype html><style>body{margin:0}p,section{margin:0;width:120px;height:30px;font:16px/24px monospace}
img{width:12px;height:12px} .first{text-indent:25%} .forced{text-indent:40px each-line} .hang{text-indent:hanging 36px}
.negative{margin-left:20px;text-indent:-10px}
</style><p class="first"><img src="ink.png"></p><p class="forced" style="height:60px"><img src="ink.png"><br><img src="ink.png"></p>
<p class="hang" style="height:60px"><img src="ink.png"><br><img src="ink.png"></p>
<section class="first"><p style="width:80px"><img src="ink.png"></p></section>
<p class="negative"><img src="ink.png"></p>''')
        points = ((2, 5), (31, 5), (41, 35), (41, 47), (1, 95), (37, 107), (21, 155), (11, 185))
        self.assertEqual([image.rgb(x, y) for x, y in points], [0xFFFFFF] + [0x0898B0] * 7)

    def test_text_indent_distinguishes_hard_breaks_from_wraps(self):
        (self.site / "ink.png").write_bytes(square_png())
        base = '''<!doctype html><style>body{margin:0}p{margin:0;width:40px}
img{width:12px;height:12px}</style>'''
        pictures = '<img src="ink.png">'
        first = self.render(base + '<p style="width:50px;text-indent:30px each-line">' + pictures * 2 + '<br>' + pictures + '</p>')
        hanging = self.render(base + '<p style="text-indent:hanging 20px each-line">' + pictures * 4 + '<br>' + pictures + '</p>')
        points = ((0, 5), (30, 5), (0, 17), (30, 17), (0, 29), (30, 29))
        self.assertEqual([first.rgb(x, y) for x, y in points],
                         [0xFFFFFF, 0x0898B0, 0x0898B0, 0xFFFFFF, 0xFFFFFF, 0x0898B0])
        self.assertEqual([hanging.rgb(x, y) for x, y in points],
                         [0x0898B0, 0x0898B0, 0xFFFFFF, 0x0898B0, 0x0898B0, 0xFFFFFF])

    def test_overflow_clips_long_text_at_the_padding_edge_not_the_line_width(self):
        image = self.render('''<!doctype html><style>body{margin:0}
section{width:20px;height:30px;font:20px/30px monospace;white-space:nowrap}
a{color:#227755} .vertical{overflow-y:clip} .horizontal{overflow-x:clip;padding-right:50px}
</style><section class="vertical"><a>MMMMMMMMMMMM</a></section>
<section class="horizontal"><a>MMMMMMMMMMMM</a></section>''')
        self.assertTrue(any(image.rgb(30, y) != 0xFFFFFF for y in range(0, 30)))
        self.assertTrue(any(image.rgb(60, y) != 0xFFFFFF for y in range(30, 60)))
        self.assertTrue(all(image.rgb(70, y) == 0xFFFFFF for y in range(30, 60)))

    def test_css_math_mixes_units_and_resolves_at_the_box(self):
        source = '''<style>:root{font-size:20px; --gutter:16px} body{margin:0}
main {width:400px; height:100px; font-size:15px; background:#edf2f7}
article {width:calc(75% - var(--gutter) + 2 * 1em + 0.5rem);
         height:calc(60% / 2 + 5px); background:#3467aa}
section {font-size:clamp(12px, 1rem, 30px); line-height:calc(1.5);
         width:clamp(80px, min(200px, 25vw), 180px);
         padding:calc(1px /* closing ) inside a comment */ + 2px) max(0px, 10px - 3px);
         border:calc(2px * 2) solid #586988; background:#edf2f7}
aside {width:clamp(90px, 200px, 60px); height:calc(10px + (2px + 3px) * 2); background:#227755}
</style><main><article></article></main><section>Math</section><aside></aside>'''
        expected = '''<style>:root{font-size:20px} body{margin:0}
main {width:400px; height:100px; font-size:15px; background:#edf2f7}
article {width:324px; height:35px; background:#3467aa}
section {font-size:20px; line-height:1.5; width:160px; padding:3px 7px;
         border:4px solid #586988; background:#edf2f7}
aside {width:90px; height:20px; background:#227755}
</style><main><article></article></main><section>Math</section><aside></aside>'''
        self.assertTrue(self.render(source).pixels == self.render(expected).pixels)

    def test_css_math_respects_types_precedence_and_fallback(self):
        image = self.render('''<style>body{margin:0}
article {width:100px; height:20px; background:#227755}
.invalid {width:calc(30px + 2); height:calc(50px / 0)}
.spacing {width:calc(10px+20px); height:calc(10px +20px)}
.dimensions {width:calc(10px * 2px); height:clamp(12px, 18px)}
.precedence {width:calc((20px + 30px) * 2 / 2 + 10px); background:#3467aa}
.zero {width:min(calc(1px - 2px), 200px)}
@supports (width:clamp(10px, calc(10% + 20px), 80px)) {.precedence {height:24px}}
@supports (width:calc(1px + 2)) {.precedence {background:#ff0000}}
</style><article class="invalid"></article><article class="spacing"></article>
<article class="dimensions"></article><article class="precedence"></article>
<article class="zero"></article>''')
        self.assertEqual([image.rgb(x, y) for x, y in ((99, 19), (99, 39), (99, 59), (59, 83),
                                                        (60, 83), (0, 84), (0, 92))],
                         [0x227755, 0x227755, 0x227755, 0x3467AA, 0xFFFFFF, 0xFFFFFF, 0xFFFFFF])

    def test_css_math_applies_to_grid_flex_and_inherited_dimensions(self):
        image = self.render('''<style>body{margin:0}
main{display:grid;width:320px;grid-template-columns:calc(25% + 10px) minmax(calc(20px + 5%), 1fr);
     column-gap:min(2vw, 10px)}
main > div {height:max(15px, 20px);background:#227755} main > .two {background:#3467aa}
section {display:flex;width:300px;gap:calc(5px * 2);font-size:20px}
section > div {flex:0 0 calc(40% - 10px); width:calc(3em + 20px); height:20px; background:#edf2f7}
section article {width:inherit; font-size:10px; height:20px; background:#aa5522}
</style><main><div></div><div class="two"></div></main>
<section><div><article></article></div><div></div></section>''')
        self.assertEqual([image.rgb(x, y) for x, y in ((89, 10), (90, 10), (99, 10), (100, 10), (319, 10),
                                                        (79, 25), (80, 25), (110, 25), (120, 25), (229, 25), (230, 25))],
                         [0x227755, 0xFFFFFF, 0xFFFFFF, 0x3467AA, 0x3467AA,
                          0xAA5522, 0xEDF2F7, 0xFFFFFF, 0xEDF2F7, 0xEDF2F7, 0xFFFFFF])

    def test_css_math_handles_indefinite_percentages_and_font_shorthand(self):
        markup = '<main><div><article></article></div><div></div></main><p>Font math</p>'
        source = '<style>body{margin:0}main{display:flex;flex-flow:column;gap:calc(10px + 5%)}' \
                 'main > div{height:10px;background:#3467aa}article{height:clamp(10px,3vh,20px);background:#227755}' \
                 'p{margin:0;font:700 calc(8px + 8px)/max(1.25,1) sans-serif}</style>'
        expected = '<style>body{margin:0}main{display:flex;flex-flow:column;gap:10px}' \
                   'main > div{height:10px;background:#3467aa}article{height:14px;background:#227755}' \
                   'p{margin:0;font:700 16px/1.25 sans-serif}</style>'
        self.assertTrue(self.render(source + markup).pixels == self.render(expected + markup).pixels)

    def test_css_math_accepts_open_clamp_bounds_and_viewport_extremes(self):
        source = '''<style>body{margin:0}
article {width:clamp(none, 30vmin, 200px); height:clamp(8px, 2vmax, none); background:#3467aa}
section {width:clamp(none,calc(20vmax - 30vmin),none); height:5vmin; background:#227755}
</style><article></article><section></section>'''
        expected = '''<style>body{margin:0}
article {width:144px; height:13px; background:#3467aa}
section {width:0; height:24px; background:#227755}
</style><article></article><section></section>'''
        self.assertTrue(self.render(source).pixels == self.render(expected).pixels)

    def test_implicit_document_elements_apply_body_and_child_styles(self):
        style = "<style>body {margin:0; background:#dde7ec} html > body > p {margin:0; background:#a67c43}</style>"
        implicit = self.render(style + "<p>First paragraph</p>")
        explicit = self.render("<html><head>" + style + "</head><body><p>First paragraph</p></body></html>")
        self.assertEqual(implicit.pixels, explicit.pixels)
        self.assertEqual(implicit.rgb(500, 4), 0xA67C43)
        self.assertEqual(implicit.rgb(500, 50), 0xDDE7EC)

    def test_empty_inline_anchor_retains_its_flow_position(self):
        page = '''<style>body{margin:0} .before{height:520px;background:#222244}
.after{height:640px;background:#669966}</style><div class="before"></div>
<a id="section"></a><div class="after"></div>'''
        self.assertEqual(self.render(page).rgb(12, 12), 0x222244)
        self.assertEqual(self.render(page, "#section").rgb(12, 12), 0x669966)

    def test_table_cells_share_columns_and_pre_preserves_newlines(self):
        image = self.render('''<style>body {margin:0}
table {width:300px} td {height:32px}
.red {background:#bb3344} .blue {background:#5588cc}
pre {padding:0; margin:0; color:black; font:normal; font-size:20px; line-height:24px}
</style><table><tbody><tr><td class="red"></td><td class="blue"></td></tr>
<tr><td class="blue"></td><td class="red"></td></tr></tbody></table>
<pre>      X\nX</pre>''')
        self.assertEqual(image.rgb(20, 15), 0xBB3344)
        self.assertEqual(image.rgb(160, 15), 0x5588CC)
        self.assertEqual(image.rgb(20, 45), 0x5588CC)
        self.assertEqual(image.rgb(160, 45), 0xBB3344)
        first = {x for x in range(110) for y in range(64, 88) if image.rgb(x, y) < 0x808080}
        second = {x for x in range(110) for y in range(88, 112) if image.rgb(x, y) < 0x808080}
        self.assertTrue(first and second)
        self.assertGreater(min(first), max(second) + 32)

    def test_invalid_color_falls_back_and_transparent_border_keeps_spacing(self):
        image = self.render('''<style>body { margin:0; background:#edf5ff; }
section { width:70px; height:30px; border:4px solid transparent; }
section { background:#558899; background:rgb(0, 128 255); }
</style><section></section><button>OK</button>''')
        self.assertEqual(image.rgb(1, 1), 0x558899)
        self.assertEqual(image.rgb(12, 12), 0x558899)
        self.assertEqual(image.rgb(8, 43), 0xEFEFEF)
        self.assertEqual(image.rgb(160, 43), 0xEDF5FF)

    def test_gradient_alpha_and_background_shorthand_cascade(self):
        image = self.render('''<style>
body {margin:0; background-color:rgba(0,0,0,.5)}
section {height:40px; width:200px; margin-bottom:10px; border-radius:12px}
.gradient {background:linear-gradient(to right, red 20%, rgb(0 255 0) 50%, blue 80%)}
.keep {background-image:linear-gradient(90deg, #f008 20%, #f008 80%); background-color:#204060}
.reset {background-image:linear-gradient(red,blue); background:#123456}
.fallback {background:#567890; background:linear-gradient(red 20%, not-a-color)}
.combined {background:hsl(180 50% 40%) linear-gradient(transparent, #0080);}
</style><section class="gradient"></section><section class="keep"></section>
<section class="reset"></section><section class="fallback"></section><section class="combined"></section>''')
        self.assertIn(image.rgb(400, 200), (0x7F7F7F, 0x808080))
        self.assertEqual(image.rgb(0, 0), image.rgb(400, 200))
        self.assertEqual(image.rgb(30, 20), 0xFF0000)
        self.assertGreater((image.rgb(99, 20) >> 8) & 255, 245)
        self.assertEqual(image.rgb(175, 20), 0x0000FF)
        for shift, value in ((16, 151), (8, 30), (0, 45)):
            self.assertLessEqual(abs(((image.rgb(80, 70) >> shift) & 255) - value), 1)
        self.assertEqual(image.rgb(80, 120), 0x123456)
        self.assertEqual(image.rgb(80, 170), 0x567890)
        self.assertEqual(image.rgb(80, 220), 0x339999)

    def test_box_shadow_does_not_change_layout_and_border_stays_inside(self):
        image = self.render('''<style>body {margin:0; padding:30px}
.card {width:100px; height:50px; border:3px solid #2f4858; border-radius:13px;
        background:#f0f5f9; box-shadow:0 6px 14px 2px rgb(0 0 0 / 40%)}
.next {width:20px; height:12px; background:#338899}
</style><div class="card"></div><div class="next"></div>''')
        self.assertEqual(image.rgb(80, 30), 0x2F4858)
        self.assertEqual(image.rgb(80, 50), 0xF0F5F9)
        self.assertEqual(image.rgb(35, 86), 0x338899)
        self.assertLess(image.rgb(80, 93), image.rgb(80, 101))
        self.assertEqual(image.rgb(80, 118), 0xFFFFFF)

    def test_object_fit_contain_centers_and_cover_clips_a_rounded_image(self):
        (self.site / "image.png").write_bytes(square_png())
        image = self.render('''<style>body{margin:0}
img {display:block; width:120px; height:60px; background:#e8edf2}
.contain {object-fit:contain} .cover {object-fit:cover; border-radius:14px}
</style><img class="contain" src="image.png"><img class="cover" src="image.png">''')
        self.assertEqual(image.rgb(10, 30), 0xE8EDF2)
        self.assertEqual(image.rgb(40, 30), 0x0898B0)
        self.assertEqual(image.rgb(10, 90), 0x0898B0)
        self.assertEqual(image.rgb(0, 60), 0xFFFFFF)

    def test_grid_tracks_use_fixed_lengths_and_fractional_weights(self):
        image = self.render('''<style>body {margin:0}
.grid {display:grid; width:360px; grid-template-columns:80px minmax(0,2fr) 1fr; gap:12px 5px}
.grid > div {height:25px} .a {background:#a83344} .b {background:#349f84} .c {background:#297db9}
.fluid {display:grid; grid-template-columns:repeat(auto-fit, minmax(140px, 1fr)); gap:8px; width:360px; margin-top:60px}
.fluid > div {height:25px; background:#8b4f98}
</style><div class="grid"><div class="a"></div><div class="b"></div><div class="c"></div></div>
<div class="fluid"><div></div><div></div><div></div></div>''')
        self.assertEqual([image.rgb(x, 12) for x in (79, 83, 86, 264, 267, 359, 360)],
                         [0xA83344, 0xFFFFFF, 0x349F84, 0x349F84, 0xFFFFFF, 0x297DB9, 0xFFFFFF])
        self.assertEqual([image.rgb(x, y) for x, y in ((174, 94), (179, 94), (190, 94), (174, 127), (190, 127))],
                         [0x8B4F98, 0xFFFFFF, 0x8B4F98, 0x8B4F98, 0xFFFFFF])

    def test_grid_row_tracks_size_items_and_reserve_empty_rows(self):
        image = self.render('''<style>body{margin:0}
main,section{display:grid;grid-template-columns:50px 50px;row-gap:4px}
main{height:100px;--row:calc(10px + 10%);grid-template-rows:var(--row) 30px;grid-auto-rows:10px}
main>div{background:#a83344} main span{display:block;height:50%;background:#349f84}
main>div:nth-child(n+3){background:#297db9}
section{grid-template-rows:repeat(2, 10px);background:#edf2f7}
section div{background:#8b4f98} footer{height:5px;background:#a83344}
</style><main><div><span></span></div><div></div><div></div><div></div><div></div></main>
<section><div></div></section><footer></footer>''')
        self.assertEqual([image.rgb(5, y) for y in (0, 9, 10, 19, 20, 23, 24, 53, 54, 57, 58, 67, 68)],
                         [0x349F84, 0x349F84, 0xA83344, 0xA83344, 0xFFFFFF, 0xFFFFFF,
                          0x297DB9, 0x297DB9, 0xFFFFFF, 0xFFFFFF, 0x297DB9, 0x297DB9, 0xFFFFFF])
        self.assertEqual([image.rgb(5, y) for y in (100, 109, 110, 114, 123, 124, 129)],
                         [0x8B4F98, 0x8B4F98, 0xEDF2F7, 0xEDF2F7, 0xEDF2F7, 0xA83344, 0xFFFFFF])

    def test_grid_row_gap_uses_definite_height_even_for_narrow_columns(self):
        image = self.render('''<style>body{margin:0}
main{display:grid;width:20px;height:100px;grid-template-rows:repeat(2, 10px);row-gap:50%}
main div{background:#297db9}
</style><main><div></div><div></div></main>''')
        self.assertEqual([image.rgb(5, y) for y in (9, 10, 59, 60, 69, 70)],
                         [0x297DB9, 0xFFFFFF, 0xFFFFFF, 0x297DB9, 0x297DB9, 0xFFFFFF])

    def test_grid_fixed_row_does_not_grow_when_a_child_overflows(self):
        image = self.render('''<style>body{margin:0}
main{display:grid;width:70px;grid-template-rows:50% 15px;grid-auto-rows:12px;row-gap:4px}
span{display:block;height:16px;background:#349f84}
.overflow{height:50px;background:#a83344} .last{background:#297db9}
footer{width:70px;height:6px;background:#8b4f98}
</style><main><div><span></span></div><div class="overflow"></div><div class="last"></div></main><footer></footer>''')
        self.assertEqual([image.rgb(5, y) for y in (15, 16, 19, 20, 38, 39, 50, 51, 56, 57, 69, 70)],
                         [0x349F84, 0xFFFFFF, 0xFFFFFF, 0xA83344, 0xA83344, 0x297DB9,
                          0x297DB9, 0x8B4F98, 0x8B4F98, 0xA83344, 0xA83344, 0xFFFFFF])

    def test_grid_repeat_accepts_track_lists_and_preserves_prior_valid_values(self):
        image = self.render('''<style>body{margin:0}
section{display:grid;grid-template-columns:5px repeat(2, 10px/* column */20px) 5px;
        grid-template-rows:repeat(2, 6px /* row */ 10px) 4px;grid-template-rows:repeat(5, 6px 10px);
        gap:1px 2px;background:#eeeeee;width:85px}
section div{background:#349f84}footer{height:4px;background:#297db9}
@supports (grid-template-rows: repeat(2, 6px 10px) 4px) {section div:nth-child(2){background:#a83344}}
</style><section>&#32;<div></div><div></div><div></div><div></div><div></div><div></div><div></div></section><footer></footer>''')
        self.assertEqual([image.rgb(x, 2) for x in (4, 5, 7, 16, 17, 19, 38, 39, 41, 72, 73, 75, 79, 80)],
                         [0x349F84, 0xEEEEEE, 0xA83344, 0xA83344, 0xEEEEEE, 0x349F84, 0x349F84,
                          0xEEEEEE, 0x349F84, 0x349F84, 0xEEEEEE, 0x349F84, 0x349F84, 0xEEEEEE])
        self.assertEqual([image.rgb(4, y) for y in (5, 6, 7, 16, 17, 39, 40, 43, 44)],
                         [0x349F84, 0xEEEEEE, 0x349F84, 0x349F84, 0xEEEEEE, 0xEEEEEE, 0x297DB9, 0x297DB9, 0xFFFFFF])

    def test_grid_row_alignment_resolves_margins_against_column_width(self):
        image = self.render('''<style>body{margin:0}
main{display:grid;grid-template-columns:100px 100px;grid-template-rows:60px}
main div{width:20px;margin-bottom:20%;background:red}
main span{display:block;height:100%;background:green}
main .end{height:10px;align-self:end;background:blue}
</style><main><div><span></span></div><div class="end"></div></main>''')
        self.assertEqual([image.rgb(5, y) for y in (0, 39, 40, 55)],
                         [0x008000, 0x008000, 0xFFFFFF, 0xFFFFFF])
        self.assertEqual([image.rgb(105, y) for y in (29, 30, 39, 40)],
                         [0xFFFFFF, 0x0000FF, 0x0000FF, 0xFFFFFF])

    def test_flex_wrap_justifies_each_line_and_aligns_items(self):
        image = self.render('''<style>body {margin:0}
main {display:flex; width:260px; flex-wrap:wrap; gap:12px 8px; justify-content:space-between; align-items:center; background:#edf2f7}
main > div {flex:0 0 100px; height:20px; background:#cc5544}
main > div.tall {height:40px; background:#336699}
section {display:flex; width:260px; gap:10px}
section > div {height:20px; flex:1; background:#a05080}
section > div.big {flex:2; background:#48a080}
</style><main><div></div><div class="tall"></div><div></div></main>
<section><div></div><div class="big"></div></section>''')
        self.assertEqual([image.rgb(x, y) for x, y in ((0, 3), (0, 10), (159, 16), (160, 16), (0, 48), (0, 58))],
                         [0xEDF2F7, 0xCC5544, 0xEDF2F7, 0x336699, 0xEDF2F7, 0xCC5544])
        self.assertEqual([image.rgb(x, 78) for x in (82, 84, 95, 259, 260)],
                         [0xA05080, 0xFFFFFF, 0x48A080, 0x48A080, 0xFFFFFF])

    def test_flex_cross_axis_uses_the_definite_container_height(self):
        image = self.render('''<style>body {margin:0}
main {display:flex; height:120px; width:200px; gap:10px; justify-content:center; align-items:center}
main > div {width:40px; height:20px; background:#347a86}
main .end {align-self:flex-end; background:#a64562}
</style><main><div></div><div class="end"></div></main>''')
        self.assertEqual([image.rgb(x, y) for x, y in ((55, 49), (55, 50), (105, 99), (105, 100))],
                         [0xFFFFFF, 0x347A86, 0xFFFFFF, 0xA64562])

    def test_flex_column_grows_items_and_aligns_nested_content(self):
        image = self.render('''<style>body {margin:0}
main {display:flex; flex-direction:column; width:200px; height:160px; gap:10px 30px; align-items:center; background:#f2f3f4}
.first {width:60px; height:20px; background:#bb3344}
.fill {display:flex; flex-direction:column; justify-content:flex-end; width:40px;
       flex:1 1 30px; align-self:flex-end; background:#488059}
.fill > div {height:20px; background:#236ab0}
.last {width:80px; height:20px; background:#aa4499}
</style><main><div class="first"></div><section class="fill"><div></div></section><div class="last"></div></main>''')
        self.assertEqual([image.rgb(x, y) for x, y in ((69, 10), (70, 10), (180, 29), (180, 30),
                                                        (180, 109), (180, 110), (180, 130), (60, 140))],
                         [0xF2F3F4, 0xBB3344, 0xF2F3F4, 0x488059, 0x488059, 0x236AB0, 0xF2F3F4, 0xAA4499])

    def test_flex_flow_reverses_rows_and_distributes_wrapped_lines(self):
        image = self.render('''<style>body {margin:0}
main {display:flex; flex-flow:row-reverse wrap-reverse; align-content:space-between; align-items:flex-start;
      width:220px; height:120px; gap:10px; background:#edf2f7}
main > div {flex:0 0 90px; height:20px; background:#bb3344}
main .tall {height:40px; background:#5588cc}
main .last {background:#228855}
</style><main><div></div><div class="tall"></div><div class="last"></div></main>''')
        self.assertEqual([image.rgb(x, y) for x, y in ((129, 5), (130, 5), (130, 20), (50, 79),
                                                        (50, 80), (139, 99), (139, 100), (219, 119))],
                         [0xEDF2F7, 0x228855, 0xEDF2F7, 0xEDF2F7, 0x5588CC, 0xEDF2F7, 0xBB3344, 0xBB3344])

    def test_flex_column_auto_height_keeps_flex_shorthand_content(self):
        image = self.render('''<style>body {margin:0}
main {display:flex; flex-flow:column-reverse; width:120px; gap:5px}
section {display:flex; flex-direction:column; flex:1; background:#bb3344}
section > div {flex:1; line-height:22px}
aside {height:20px; background:#5588cc}
</style><main><section><div>Text</div></section><aside></aside></main>''')
        self.assertEqual([image.rgb(110, y) for y in (0, 19, 20, 25, 46, 47)],
                         [0x5588CC, 0x5588CC, 0xFFFFFF, 0xBB3344, 0xBB3344, 0xFFFFFF])

    def test_nested_reversed_column_keeps_its_natural_height(self):
        image = self.render('''<style>body {margin:0}
main, section {display:flex; flex-flow:column; width:120px}
section {flex-flow:column-reverse; gap:4px}
section div {line-height:20px; background:#bb3344}
section .last {background:#5588cc}
footer {height:10px; background:#228855}
</style><main><section><div>First</div><div class="last">Second</div></section><footer></footer></main>''')
        self.assertEqual([image.rgb(110, y) for y in (0, 19, 20, 23, 24, 43, 44, 53, 54)],
                         [0x5588CC, 0x5588CC, 0xFFFFFF, 0xFFFFFF, 0xBB3344, 0xBB3344, 0x228855, 0x228855, 0xFFFFFF])

    def test_measuring_an_auto_column_does_not_make_height_definite(self):
        image = self.render('''<style>body {margin:0}
main, section {display:flex; flex-flow:column; width:120px}
section div {flex:1; line-height:20px; background:#bb3344}
section .last {background:#5588cc}
</style><main><section><div>First<br>Next line</div><div class="last">Second</div></section></main>''')
        self.assertEqual([image.rgb(110, y) for y in (0, 39, 40, 59, 60)],
                         [0xBB3344, 0xBB3344, 0x5588CC, 0x5588CC, 0xFFFFFF])

    def test_nested_column_min_height_does_not_replace_its_content_height(self):
        image = self.render('''<style>body {margin:0}
main {display:flex; flex-flow:column; width:120px; height:300px}
section {display:flex; flex-flow:column; min-height:100px; background:#edf2f7}
.growing {flex-grow:1} .content {height:160px; background:#bb3344}
.inner-end {height:20px; background:#5588cc}
footer {height:15px; background:#228855}
</style><main><article><section><div class="growing"><div class="content"></div></div>
<div class="inner-end"></div></section></article><footer></footer></main>''')
        self.assertEqual([image.rgb(90, y) for y in (100, 159, 160, 179, 180, 194, 195)],
                         [0xBB3344, 0xBB3344, 0x5588CC, 0x5588CC, 0x228855, 0x228855, 0xFFFFFF])

    def test_deep_auto_height_flex_layout_preserves_text(self):
        styles = '<style>body{margin:0}section{display:flex;flex-flow:column}p{margin:0;line-height:18px}</style>'
        text = ''.join(f'<p>Description {i}: A line of text that needs measuring and may wrap.</p>' for i in range(720))
        base = self.render(styles + text)
        deep = self.render(styles + '<section>' * 96 + text + '</section>' * 96)
        self.assertEqual(deep.pixels, base.pixels)

    def test_column_shrink_uses_the_intrinsic_height_before_max_height(self):
        image = self.render('''<style>body {margin:0}
main {display:flex; flex-flow:column; height:110px; width:100px}
section {min-height:0; background:#5588cc}
section.limit {max-height:50px; background:#bb3344}
section > div {height:100px}
</style><main><section class="limit"><div></div></section><section><div></div></section></main>''')
        self.assertEqual([image.rgb(95, y) for y in (0, 49, 50, 109, 110)],
                         [0xBB3344, 0xBB3344, 0x5588CC, 0x5588CC, 0xFFFFFF])

    def test_flex_overflow_does_not_move_the_following_element(self):
        image = self.render('''<style>body {margin:0}
main {display:flex; flex-flow:column; width:100px}
section {display:flex; flex-flow:column; height:60px}
section > div {flex:none; height:40px; background:#bb3344}
footer {height:10px; width:50px; background:#228855}
</style><main><article><section><div></div><div></div></section></article><footer></footer></main>''')
        self.assertEqual([image.rgb(x, y) for x, y in ((25, 59), (25, 60), (25, 69), (25, 70), (75, 79), (75, 80))],
                         [0xBB3344, 0x228855, 0x228855, 0xBB3344, 0xBB3344, 0xFFFFFF])

    def test_reversed_column_can_overflow_above_the_viewport(self):
        image = self.render('''<style>body {margin:0}
main {display:flex; flex-flow:column-reverse; height:30px; width:60px}
main > div {flex:none; height:20px; background:#bb3344}
main .second {background:#5588cc}
footer {height:10px; background:#228855}
</style><main><div></div><div class="second"></div><div></div></main><footer></footer>''')
        self.assertEqual([image.rgb(50, y) for y in (0, 9, 10, 29, 30, 39, 40)],
                         [0x5588CC, 0x5588CC, 0xBB3344, 0xBB3344, 0x228855, 0x228855, 0xFFFFFF])

    def test_reverse_wrapping_overflows_from_the_definite_cross_end(self):
        image = self.render('''<style>body {margin:0}
main {display:flex; flex-flow:row wrap-reverse; height:30px; width:60px}
main > div {flex:none; width:50px; height:20px; background:#bb3344}
main .second {background:#5588cc}
footer {height:10px; background:#228855}
</style><main><div></div><div class="second"></div><div></div></main><footer></footer>''')
        self.assertEqual([image.rgb(45, y) for y in (0, 9, 10, 29, 30, 39, 40)],
                         [0x5588CC, 0x5588CC, 0xBB3344, 0xBB3344, 0x228855, 0x228855, 0xFFFFFF])

    def test_flex_redistributes_size_limits_and_uses_auto_margins(self):
        image = self.render('''<style>body {margin:0}
main {display:flex; width:200px; height:20px}
main > div {flex:1; background:#5588cc}
main .first {max-width:60px; background:#bb3344}
section {display:flex; flex-flow:column; width:120px; height:100px; gap:5px; background:#edf2f7}
section > div {height:20px; width:40px; background:#228855}
section .last {margin-top:auto; margin-left:auto; background:#bb3344}
</style><main><div class="first"></div><div></div></main><section><div></div><div class="last"></div></section>''')
        self.assertEqual([image.rgb(x, y) for x, y in ((59, 5), (60, 5), (199, 5), (200, 5),
                                                        (25, 35), (81, 99), (79, 100), (80, 100))],
                         [0xBB3344, 0x5588CC, 0x5588CC, 0xFFFFFF, 0x228855, 0xEDF2F7, 0xEDF2F7, 0xBB3344])

    def test_flex_column_wrap_resolves_percent_basis_and_height_limits(self):
        image = self.render('''<style>body {margin:0}
main {display:flex; flex-flow:wrap column; width:200px; height:90px; max-height:70px;
      gap:10px 20px; align-content:stretch; background:#edf2f7}
main > div {flex:0 0 50%; background:#bb3344}
main > div.next {background:#5588cc}
section {display:flex; flex-direction:column; width:100px; height:100px; gap:10px}
section > div {flex:1 1 80px; background:#228855}
section .first {min-height:65px; background:#bb3344}
</style><main><div></div><div class="next"></div></main><section><div class="first"></div><div></div></section>''')
        self.assertEqual([image.rgb(x, y) for x, y in ((89, 34), (90, 34), (109, 34), (110, 34),
                                                        (110, 35), (110, 69), (0, 134), (0, 135), (0, 145), (0, 169))],
                         [0xBB3344, 0xEDF2F7, 0xEDF2F7, 0x5588CC, 0xEDF2F7, 0xEDF2F7,
                          0xBB3344, 0xFFFFFF, 0x228855, 0x228855])

    def test_definite_flex_row_stretches_the_layout_inside_nested_items(self):
        image = self.render('''<style>body {margin:0}
main {display:flex; width:200px; height:120px}
section {display:flex; flex-flow:column; justify-content:space-between; flex:1; background:#edf2f7}
section > div {height:20px; background:#228855}
</style><main><section><div></div><div></div></section></main>''')
        self.assertEqual([image.rgb(100, y) for y in (0, 19, 20, 99, 100, 119, 120)],
                         [0x228855, 0x228855, 0xEDF2F7, 0xEDF2F7, 0x228855, 0x228855, 0xFFFFFF])

    def test_flex_row_stretch_respects_a_percentage_max_height(self):
        image = self.render('''<style>body {margin:0}
main {display:flex; width:100px; height:100px; background:#edf2f7}
section {flex:1; max-height:50%; background:#5588cc}
</style><main><section></section></main>''')
        self.assertEqual([image.rgb(50, y) for y in (0, 49, 50, 99, 100)],
                         [0x5588CC, 0x5588CC, 0xEDF2F7, 0xEDF2F7, 0xFFFFFF])

    def test_wrapped_flex_rows_lay_out_stretched_nested_items_at_final_height(self):
        image = self.render('''<style>body {margin:0}
main {display:flex; flex-wrap:wrap; width:100px; height:100px}
section {display:flex; flex-flow:column; justify-content:space-between;
         flex:0 0 100px; background:#edf2f7}
section > div {height:10px; background:#228855}
section .last {background:#5588cc}
</style><main><section><div></div><div class="last"></div></section>
<section><div></div><div class="last"></div></section></main>''')
        self.assertEqual([image.rgb(50, y) for y in (0, 9, 10, 39, 40, 49, 50, 59, 60, 89, 90, 99, 100)],
                         [0x228855, 0x228855, 0xEDF2F7, 0xEDF2F7, 0x5588CC, 0x5588CC,
                          0x228855, 0x228855, 0xEDF2F7, 0xEDF2F7, 0x5588CC, 0x5588CC, 0xFFFFFF])

    def test_nonshrinking_image_keeps_its_preferred_width_in_a_row(self):
        (self.site / "image.png").write_bytes(square_png())
        image = self.render('''<style>body {margin:0}section {display:flex; width:100px}
section .fixed {flex:none}</style><section><img class="fixed" src="image.png" width="180" height="40"></section>
<section><img src="image.png" width="180" height="40"></section>''')
        self.assertEqual([image.rgb(x, y) for x, y in ((99, 10), (100, 10), (179, 10), (180, 10),
                                                        (99, 50), (100, 50))],
                         [0x0898B0, 0x0898B0, 0x0898B0, 0xFFFFFF, 0x0898B0, 0xFFFFFF])

    def test_max_height_constrains_image_pixels_for_explicit_and_natural_heights(self):
        (self.site / "image.png").write_bytes(square_png())
        image = self.render('''<style>body {margin:0}
main {display:flex; gap:10px} img {width:100px; max-height:30px} .explicit {height:100px}
</style><main><img class="explicit" src="image.png"><img src="image.png"></main>''')
        self.assertEqual([image.rgb(x, y) for x, y in ((50, 29), (50, 30), (50, 70),
                                                        (160, 29), (160, 30), (160, 70))],
                         [0x0898B0, 0xFFFFFF, 0xFFFFFF, 0x0898B0, 0xFFFFFF, 0xFFFFFF])

    def test_video_keeps_its_html_width_inside_a_flex_column(self):
        image = self.render('''<style>body {margin:0}
main {display:flex; flex-flow:column; width:180px; background:#edf2f7}
video {background:#5588cc}
</style><main><video width="80" height="40"></video></main>''')
        self.assertEqual([image.rgb(x, 2) for x in (78, 79, 80)], [0x5588CC, 0x5588CC, 0xEDF2F7])

    def test_raster_formats_and_grid_row_stretch(self):
        (self.site / "mark.jpg").write_bytes(JPEG)
        (self.site / "mark.webp").write_bytes(WEBP)
        image = self.render('''<style>body { margin:0 }
.grid {display:grid; grid-template-columns:1fr 1fr; gap:10px}
.grid > div {background:#edeffc; padding:10px}
img {display:block; width:40px}
</style><body><div class="grid"><div><img src="mark.jpg" height="70"></div>
<div><img src="mark.webp"></div></div></body>''')
        jpeg = image.rgb(20, 20)
        for shift, expected in ((16, 66), (8, 111), (0, 192)):
            self.assertLessEqual(abs(((jpeg >> shift) & 255) - expected), 2)
        self.assertEqual(image.rgb(345, 30), 0x426FC0)
        self.assertEqual(image.rgb(345, 75), 0xEDEFFC)
        self.assertEqual(image.rgb(20, 92), 0xFFFFFF)
        self.assertEqual(image.rgb(345, 92), 0xFFFFFF)

    def test_css_height_auto_uses_intrinsic_image_ratio(self):
        (self.site / "image.png").write_bytes(square_png(4, 4))
        for display in ("inline", "block"):
            with self.subTest(display=display):
                image = self.render(f'''<style>body {{ margin:0 }}
img {{ display:{display}; width:40px; height:auto }}</style>
<img src="image.png" width="100" height="100">''')
                self.assertEqual(image.rgb(20, 30), 0x0898B0)
                self.assertEqual(image.rgb(20, 60), 0xFFFFFF)

    def test_reflow_recascades_media_and_preserves_link_targets(self):
        (self.site / "responsive.css").write_text('''
@import "narrow.css" (max-width:480px);
body { margin:0; --card:#840020; }
main { display:grid; grid-template-columns:1fr 1fr; grid-template-rows:52px; gap:12px; }
main > a { padding:10px; background:var(--card); }
''', encoding="utf-8")
        (self.site / "narrow.css").write_text('''
body main { grid-template-columns:1fr; grid-template-rows:48px 64px; --card:#005580; }
''', encoding="utf-8")
        page = self.site / "responsive.html"
        page.write_text('''<link rel="stylesheet" href="responsive.css"><body>
<main><a id="first" href="#first">First card</a><a id="second" href="#second">Second card</a></main>
</body>''', encoding="utf-8")
        fixture = self.site / "reflow"
        built = subprocess.run([str(ROOT / "volt"), "tests/fixtures/browser_visual.volt", "-o", str(fixture)],
                               cwd=ROOT, timeout=30, capture_output=True, text=True)
        self.assertEqual(built.returncode, 0, built.stdout + built.stderr)
        result = subprocess.run([str(fixture), str(page)], timeout=8, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_failed_sheet_and_invalid_or_unconfined_images_keep_content(self):
        (self.site / "escaped.css").symlink_to(self.directory / "outside.css")
        (self.directory / "outside.css").write_text("body { background: red }", encoding="utf-8")
        (self.site / "broken.css").write_text("p { color: /* unterminated", encoding="utf-8")
        (self.site / "broken.png").write_bytes(square_png(100_000, 100_000))
        source = '''<link rel="stylesheet" href="escaped.css">
<link rel="stylesheet" href="broken.css">
<style>body { background:#d7e3ef; margin:0; }</style>
<body><img alt="Missing image" src="broken.png"></body>'''
        image = self.render(source)
        baseline = self.render('<style>body { background:#d7e3ef; margin:0; }</style><body>Missing image</body>')
        self.assertEqual(image.rgb(630, 470), 0xD7E3EF)
        self.assertEqual(image.pixels, baseline.pixels)

    def test_css_imports_follow_stylesheet_urls_order_and_conditions(self):
        requests = []
        routes = {
            "/page": ("text/html", '<style>body{margin:0}@import "/late.css";</style>'
                      '<style>@media screen{@import "/nested-invalid.css";}@import "/late-after-group.css";</style>'
                      '<style>@layer base, override; @import "/start.css";'
                      '@import "/false.css" supports(unknown: nope);'
                      '@import "/narrow.css" (width < 200px); .own{background:#a06030}</style>'
                      '<link rel="stylesheet" href="/linked.css">'
                      '<style>@import "/missing.css" layer(early); @import "/layers.css" layer(later);'
                      '@import "/anonymous.css" layer;'
                      '@layer later {.layered{background:#336688}.strong{background:red!important}}'
                      '@layer early {.layered{background:red}.strong{background:#984488!important}}'
                      '</style>'
                      '<div class="nested"></div><div class="own"></div><div class="linked"></div>'
                      '<div class="layered"></div><div class="strong"></div><div class="anonymous"></div>'),
            "/start.css": (None, "/styles/base.css"),
            "/styles/base.css": ("text/css", '@import url(nested/first.css); @import "/styles/base.css";'
                                 'div{width:20px;height:20px} .own{background:red}'),
            "/styles/nested/first.css": ("text/css", '@import "second.css" supports(display:block); .nested{background:#208050}'),
            "/styles/nested/second.css": ("text/css", '.nested{background:red}'),
            "/linked.css": ("text/css", '@import url("/linked-extra.css") supports((display:block));'),
            "/linked-extra.css": ("text/css", '.linked{background:#305080}'),
            "/narrow.css": ("text/css", '.nested {width:40px}'),
            "/missing.css": ("text/plain", '.strong{background:red!important}'),
            "/layers.css": ("text/css", '@import "/in-layer.css" layer(inner); .anonymous{background:red}'),
            "/in-layer.css": ("text/css", '.layered{background:red}'),
            "/anonymous.css": ("text/css", '.anonymous{background:#227755}'),
        }

        class Handler(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                requests.append(self.path)
                mime, content = routes.get(self.path, ("text/css", 'div {background:red!important}'))
                if mime is None:
                    self.send_response(302)
                    self.send_header("Location", content)
                    self.send_header("Content-Length", "0")
                    self.end_headers()
                    return
                data = content.encode()
                self.send_response(200)
                self.send_header("Content-Type", mime)
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)

            def log_message(self, *_):
                pass

        with http.server.HTTPServer(("127.0.0.1", 0), Handler) as server, self.running(server):
            result = self.render(f"http://127.0.0.1:{server.server_port}/page")
        self.assertEqual([result.rgb(10, y) for y in (10, 30, 50)], [0x208050, 0xA06030, 0x305080])
        self.assertEqual([result.rgb(10, y) for y in (70, 90, 110)], [0x336688, 0x984488, 0x227755])
        self.assertEqual(result.rgb(25, 10), 0xFFFFFF)
        self.assertEqual(requests.count("/styles/base.css"), 1)
        self.assertIn("/styles/nested/second.css", requests)
        self.assertIn("/in-layer.css", requests)
        self.assertIn("/missing.css", requests)
        self.assertNotIn("/late.css", requests)
        self.assertNotIn("/nested-invalid.css", requests)
        self.assertNotIn("/late-after-group.css", requests)
        self.assertNotIn("/false.css", requests)

    def test_css_imports_share_asset_policy_for_local_and_http_pages(self):
        folder = self.site / "styles"
        folder.mkdir()
        (folder / "linked.css").write_text('@import "nested.css"; @import "../top.css"; @import "../../outside.css";')
        (folder / "nested.css").write_text('body{margin:0;--paper:#208050}')
        (self.site / "top.css").write_text('body{background:var(--paper)}')
        (self.directory / "outside.css").write_text('body{background:red!important}')
        self.assertEqual(self.render('<link rel="stylesheet" href="styles/linked.css">').rgb(10, 10), 0x208050)

        requests = []

        class Handler(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                requests.append(self.path)
                data = b'<style>@import "/should-not-load.css"; body{background:#208050}</style>'
                self.send_response(200)
                self.send_header("Content-Type", "text/html")
                self.send_header("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'")
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)

            def log_message(self, *_):
                pass

        with http.server.HTTPServer(("127.0.0.1", 0), Handler) as server, self.running(server):
            url = f"http://127.0.0.1:{server.server_port}/page"
            self.assertEqual(self.render(url).rgb(10, 10), 0x208050)
        self.assertEqual(requests, ["/page"])

    def test_xhtml_uses_xml_tree_case_and_decoded_styles(self):
        xhtml = '''<?xml version="1.0"?>
<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Strict//EN" "http://www.w3.org/TR/xhtml1/DTD/xhtml1-strict.dtd">
<html xmlns="http://www.w3.org/1999/xhtml" lang="en" xml:lang="fr"><head><title>XHTML CSS</title>
<style><![CDATA[
body {margin:0} div {width:20px;height:20px;background:red}
#green[data-ink="A&amp;B"]:lang(fr) {background:#227755}
DIV, [DATA-INK] {background:red!important}
.tag + div {background:#225577}
span {display:block;height:20px;width:20px;background:red}
span:first-of-type {background:#227755}
gadget, IMG::before {display:block;height:20px;width:20px;background:#225577}
IMG::before {content:''}
]]></style><style>div.note { background: &#x23;775599 }</style></head><body>
<div id="green" data-ink="A&amp;amp;B"/><div class="tag" style="display:none"/><div/><div class="note"/>
<style xmlns="" style="display:none">div { background:red !important }</style>
<TEMPLATE><style>.extra{background:#227755 !important}</style></TEMPLATE><div class="extra"/>
<span xmlns="" style="display:none"/><span/>
<gadget xmlns="urn:example"/><IMG/>
</body></html>'''
        (self.site / "page.xht").write_text(xhtml, encoding="utf-8")
        (self.site / "invalid.xht").write_text(xhtml.replace('<div/>', '<div>'), encoding="utf-8")
        (self.site / "dtd.xht").write_text('''<!DOCTYPE html [<!ENTITY label "Example">]>
<html xmlns="http://www.w3.org/1999/xhtml"><body>&label;</body></html>''', encoding="utf-8")
        (self.site / "unresolved.xht").write_text('''<!DOCTYPE html SYSTEM "urn:example:legacy-xhtml">
<html xmlns="http://www.w3.org/1999/xhtml"><body title="One&nbsp;Two"/></html>''', encoding="utf-8")
        charset_page = '''<html xmlns="http://www.w3.org/1999/xhtml"><head>
<style>body{margin:0}div{width:20px;height:20px;background:red}[title="café"]{background:#227755}</style>
</head><body><div title="café"/></body></html>'''
        (self.site / "latin.xht").write_bytes(charset_page.encode('iso-8859-1'))
        # XML_DefaultCurrent may split an entity between callbacks while transcoding.
        attributes = ''.join(f'<span style="display:none" title="{"a" * n}&amp;b"/>' for n in range(1008, 1033))
        (self.site / "wide.xht").write_bytes(xhtml.replace('<IMG/>', '<IMG/>' + attributes).encode('utf-16'))
        class Handler(http.server.SimpleHTTPRequestHandler):
            extensions_map = {".xht": "application/xhtml+xml"}

            def guess_type(self, path):
                if Path(path).name == "latin.xht":
                    return 'application/xhtml+xml; charset="ISO-8859-1" ; profile=example'
                return super().guess_type(path)

            def log_message(self, *_):
                pass

        handler = partial(Handler, directory=self.site)
        with http.server.HTTPServer(("127.0.0.1", 0), handler) as server, self.running(server):
            origin = f"http://127.0.0.1:{server.server_port}"
            image = self.render(origin + "/page.xht")
            self.assertEqual([image.rgb(10, y) for y in range(10, 131, 20)],
                             [0x227755, 0x225577, 0x775599, 0x227755, 0x227755, 0x225577, 0x225577])
            self.assertEqual(self.render(origin + "/latin.xht").rgb(10, 10), 0x227755)
            self.assertEqual(self.render(origin + "/wide.xht").pixels, image.pixels)
            checked = subprocess.run([str(self.binary), "--check", origin + "/page.xht"],
                                     capture_output=True, text=True, timeout=6)
            self.assertEqual(checked.returncode, 0, checked.stdout + checked.stderr)
            output = self.site / "invalid.png"
            for name in ("invalid.xht", "dtd.xht", "unresolved.xht"):
                with self.subTest(name=name):
                    result = subprocess.run([str(self.binary), "--screenshot", str(output), origin + "/" + name],
                                            capture_output=True, text=True, timeout=6)
                    self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
                    self.assertFalse(output.exists())
        result = subprocess.run([str(self.binary), "--screenshot", str(output), str(self.site / "page.xht")],
                                capture_output=True, text=True, timeout=6)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(Screenshot(output).pixels, image.pixels)

    def test_http_assets_follow_only_same_origin_redirects(self):
        requests = []
        with http.server.HTTPServer(("127.0.0.1", 0), http.server.BaseHTTPRequestHandler) as other:
            cross = f"http://127.0.0.1:{other.server_port}/private.css"

            class Handler(http.server.BaseHTTPRequestHandler):
                def do_GET(self):
                    requests.append(self.path)
                    if self.path == "/go":
                        self.send_response(302)
                        self.send_header("Location", cross)
                        self.send_header("Content-Length", "0")
                        self.end_headers()
                        return
                    resources = {
                        "/page": ("text/html", b'<link rel="stylesheet" href="/go"><link rel="stylesheet" href="/style.css"><body>'
                                  + b'<img src="/mark.png" width="24" height="24">' * 20 + b'</body>'),
                        "/policy": ("text/html", b'<link rel="stylesheet" href="/style.css">'
                                    b'<style>body {--paper:red}</style>'
                                    b'<body style="--paper: blue"><img src="/blocked.png"></body>'),
                        "/style.css": ("text/css; charset=utf-8", b"body {margin:0; --paper:#aa8033; background:var(--paper)}"),
                        "/mark.png": ("image/png", square_png()),
                    }
                    mime, data = resources[self.path]
                    self.send_response(200)
                    self.send_header("Content-Type", mime)
                    if self.path == "/page":
                        self.send_header("Content-Security-Policy", "default-src 'self'; script-src 'none'")
                    elif self.path == "/policy":
                        self.send_header("Content-Security-Policy", "default-src 'none'; style-src 'self'")
                    self.send_header("Content-Length", str(len(data)))
                    self.end_headers()
                    self.wfile.write(data)

                def log_message(self, *_):
                    pass

            with http.server.HTTPServer(("127.0.0.1", 0), Handler) as server:
                with self.running(server):
                    image = self.render(f"http://127.0.0.1:{server.server_port}/page")
                    policy = self.render(f"http://127.0.0.1:{server.server_port}/policy")
                other.socket.setblocking(False)
                with self.assertRaises(BlockingIOError):
                    other.socket.accept()
        self.assertEqual(requests, ["/page", "/go", "/style.css", "/mark.png", "/policy", "/style.css"])
        self.assertEqual(image.rgb(639, 479), 0xAA8033)
        self.assertEqual(image.rgb(12, 12), 0x0898B0)
        self.assertEqual(image.rgb(19 * 24 + 12, 12), 0x0898B0)
        self.assertEqual(policy.rgb(12, 12), 0xAA8033)

    def test_gzip_expands_html_and_css_with_a_decoded_size_limit(self):
        html = gzip.compress(b'<link rel="stylesheet" href="/style"><p>Compressed response</p>')
        css = gzip.compress(b"body { background:#225566 }")
        oversized = gzip.compress(b" " * (2 * 1024 * 1024 + 1))
        observed = []

        class Handler(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                observed.append((self.path, self.headers.get("Accept-Encoding")))
                mime, data = {"/": ("text/html", html), "/style": ("text/css", css),
                              "/big": ("text/html", oversized), "/broken": ("text/html", html[:-1])}[self.path]
                self.send_response(200)
                self.send_header("Content-Type", mime)
                self.send_header("Content-Encoding", "gzip")
                if self.path == "/style":
                    self.send_header("Transfer-Encoding", "chunked")
                    self.end_headers()
                    self.wfile.write(f"{len(data):x}\r\n".encode() + data + b"\r\n0\r\n\r\n")
                else:
                    self.send_header("Content-Length", str(len(data)))
                    self.end_headers()
                    self.wfile.write(data)

            def log_message(self, *_):
                pass

        with http.server.HTTPServer(("127.0.0.1", 0), Handler) as server, self.running(server):
            url = f"http://127.0.0.1:{server.server_port}"
            self.assertEqual(self.render(url + "/").rgb(620, 460), 0x225566)
            output = self.site / "invalid.png"
            for path, message in (("/big", "too large"), ("/broken", "invalid HTTP response")):
                with self.subTest(path=path):
                    result = subprocess.run([str(self.binary), "--screenshot", str(output), url + path],
                                            capture_output=True, text=True, timeout=6)
                    self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
                    self.assertIn(message, result.stderr)
                    self.assertFalse(output.exists())
        self.assertEqual(observed, [(path, "gzip") for path in ("/", "/style", "/big", "/broken")])

    @staticmethod
    @contextmanager
    def running(server):
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            yield
        finally:
            server.shutdown()
            thread.join(timeout=2)


if __name__ == "__main__":
    unittest.main()
