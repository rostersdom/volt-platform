use browser_controller

unsafe fn transform_page(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, source: string):
    data.len = 0
    if http_append_text(data, source) < 0 or bytes_push(data, 0 as u8) < 0: panic("transform fixture allocation")
    let policy: BrowserPolicy
    if browser_prepare_loaded_document(data, "transform.html", page, BrowserViewport(220, 120), 0 as ptr<HttpTransfer>, &policy) != 0: panic("transform fixture layout")

unsafe fn transform_hit(page: ptr<BrowserPage>, x: i64, y: i64, scroll: i64, href: string):
    let target: [8193]char
    let length: i64 = browser_hit_test_view(page, scroll, x, y, 120, &target[0])
    if href == "":
        if length != -1: panic("unexpected link hit")
    elif length <= 0 or (&target[0]) as string != href: panic("wrong transformed link hit")

unsafe fn transform_pixel(surface: ptr<PaintSurface>, x: i64, y: i64) -> i64:
    return (surface.pixels[y * surface.stride + x] as i64) & 0xffffff

unsafe fn transform_translate(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    let source: string = "<style>body{margin:0;--move:translate(calc(50% + 2px), 50%) translateX(50px)}a{display:block;margin-left:10px;width:40px;height:20px}#moved{margin-top:10px;background:#aa4411;transform:var(--move);transform:translateX(10px) rotate(6)}#next{background:#115599}.spacer{height:140px}</style><a id='moved' href='#moved'></a><a id='next' href='#next'></a><div class='spacer'></div>"
    transform_page(page, data, source)
    if browser_find_anchor(page, "moved") != 10 or browser_find_anchor(page, "next") != 30 or page.document_height != 190: panic("translation changed normal flow")
    if browser_paint_on(page, surface, 0) != 0: panic("translate paint failed")
    if transform_pixel(surface, 85, 25) != 0xaa4411 or transform_pixel(surface, 12, 15) != 0xffffff or transform_pixel(surface, 12, 33) != 0x115599: panic("translation/cascade paint geometry")
    transform_hit(page, 85, 25, 0, "#moved")
    transform_hit(page, 12, 15, 0, "")
    transform_hit(page, 12, 33, 0, "#next")
    if browser_paint_on(page, surface, 14) != 0 or transform_pixel(surface, 85, 11) != 0xaa4411: panic("translation did not scroll")
    transform_hit(page, 85, 11, 14, "#moved")
    transform_hit(page, 85, 11, 0, "")

unsafe fn transform_video(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    let source: string = "<style>body{margin:0}video{margin:12px 0 0 15px;width:70px;height:45px;transform:translateX(100px)}a{display:block;position:absolute;top:22px;left:120px;width:18px;height:14px;background:#557733}.spacer{height:140px}</style><video></video><a href='#cover'></a><div class='spacer'></div>"
    transform_page(page, data, source)
    if browser_paint_on(page, surface, 8) != 0: panic("transformed video paint failed")
    if transform_pixel(surface, 116, 7) != 0x101827 or transform_pixel(surface, 122, 15) != 0x557733 or transform_pixel(surface, 16, 7) != 0xffffff: panic("transformed video paint geometry")
    if browser_video_hit_view(page, 8, 116, 7, 120) < 0 or browser_video_hit_view(page, 8, 16, 7, 120) >= 0 or browser_video_hit_view(page, 8, 122, 15, 120) >= 0: panic("transformed media hit geometry")
    if not browser_video_click_view(page, 8, 116, 7, 120) or page.storage.visual.video.node <= 0: panic("transformed video did not receive click")
    transform_hit(page, 122, 15, 8, "#cover")

unsafe fn transform_nested(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    let source: string = "<style>body{margin:0}main{margin:20px 0 0 40px;width:60px;height:30px;background:#884422;transform-origin:top left;transform:translate(90px,-10px) rotate(.25turn) scale(1.5,2)}a{display:block}#child{margin-left:12px;width:20px;height:12px;background:#336699;color:white;font:10px/11px monospace;text-decoration:none;transform:translateX(-50%)}#diamond{margin:10px 0 0 25px;width:40px;height:20px;background:#996633;transform:rotate(45deg)}#after{width:14px;height:15px;background:#008866}</style><main><a id='child' href='#child'>Hi</a></main><a id='diamond' href='#diamond'></a><div id='after'></div>"
    transform_page(page, data, source)
    if browser_find_anchor(page, "child") != 20 or browser_find_anchor(page, "after") != 80: panic("nested transforms changed normal flow")
    if browser_paint_on(page, surface, 0) != 0: panic("nested transform paint failed")
    if transform_pixel(surface, 110, 37) != 0x336699 or transform_pixel(surface, 102, 37) != 0x884422 or transform_pixel(surface, 45, 72) != 0x996633 or transform_pixel(surface, 64, 50) != 0xffffff: panic("nested/rotated paint geometry")
    let ink: bool = false
    for y in 16..30:
        for x in 111..127:
            if transform_pixel(surface, x, y) != 0x336699: ink = true
    if not ink: panic("transformed descendant text was not painted")
    transform_hit(page, 110, 37, 0, "#child")
    transform_hit(page, 102, 37, 0, "")
    transform_hit(page, 45, 72, 0, "#diamond")
    transform_hit(page, 64, 50, 0, "")

unsafe fn transform_singular(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    let source: string = "<style>body{margin:0}a{display:block;width:40px;height:20px}#under{background:#005533}#collapse{position:absolute;left:0;top:0;width:40px;height:20px;transform:rotate(30deg) scaleX(0);background:#cc0000}#collapse a{background:#bb1122}#brought{position:absolute;left:-40px;top:132px;background:#556677;transform:translate(55px,-98px);transform:scale(1e10);transform:translate(20px,);transform:translateX(20px) scale(1) scale(1) scale(1) scale(1) scale(1) scale(1) scale(1) scale(1)}#reset{margin-left:8px;background:#884477;transform:translateX(100px);transform:none}</style><a id='under' href='#under'></a><div id='collapse'><a href='#collapsed'></a></div><a id='reset' href='#reset'></a><a id='brought' href='#brought'></a>"
    transform_page(page, data, source)
    if browser_find_anchor(page, "brought") != 132: panic("translation changed absolute layout")
    if browser_paint_on(page, surface, 0) != 0: panic("singular CTM poisoned paint")
    if transform_pixel(surface, 5, 5) != 0x005533 or transform_pixel(surface, 10, 24) != 0x884477 or transform_pixel(surface, 50, 42) != 0x556677: panic("singular/reset/previously culled paint geometry")
    transform_hit(page, 5, 5, 0, "#under")
    transform_hit(page, 10, 24, 0, "#reset")
    transform_hit(page, 50, 42, 0, "#brought")

unsafe fn transform_positioned_children(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    let source: string = "<style>body{margin:0}header{height:20px}main{width:80px;height:50px;margin-left:20px;transform:translateY(10px)}a{left:20px;width:30px;height:10px}#fixed{position:fixed;top:5px;background:#117744}#absolute{position:absolute;top:20px;background:#336699}footer{height:140px}</style><header></header><main><a id='fixed' href='#fixed'></a><a id='absolute' href='#absolute'></a></main><footer></footer>"
    transform_page(page, data, source)
    if page.document_height != 210 or browser_find_anchor(page, "fixed") != 25: panic("transformed container did not retain document geometry")
    for i in 0..2:
        let scroll: i64 = i * 15
        if browser_paint_on(page, surface, scroll) != 0 or transform_pixel(surface, 42, 36 - scroll) != 0x117744 or transform_pixel(surface, 42, 51 - scroll) != 0x336699: panic("positioned child of a transformed block should scroll with it")
        transform_hit(page, 42, 36 - scroll, scroll, "#fixed")
        transform_hit(page, 42, 51 - scroll, scroll, "#absolute")

unsafe fn transform_fixed_through_sticky(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    transform_page(page, data, "<style>body{margin:0}main{height:260px;transform:translateX(4px)}header{height:50px}section{position:sticky;top:0;height:20px}a{position:fixed;top:65px;left:30px;width:20px;height:10px;background:red}footer{height:300px}</style><main><header></header><section><a href='#fixed'></a></section></main><footer></footer>")
    if browser_paint_on(page, surface, 60) != 0 or transform_pixel(surface, 35, 6) != 0xff0000 or transform_pixel(surface, 35, 16) != 0xffffff: panic("fixed child must scroll with its transformed container, not the sticky ancestor")
    transform_hit(page, 35, 6, 60, "#fixed")
    transform_hit(page, 35, 16, 60, "")
    if browser_paint_on(page, surface, 100) != 0 or transform_pixel(surface, 35, 16) != 0xffffff: panic("fixed child stayed onscreen after its container scrolled")
    transform_hit(page, 35, 16, 100, "")

unsafe fn transform_reflow(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    let source: string = "<style>body{margin:0}a{display:block;margin-left:10px;width:50%;height:18px;background:#334466;transform:translateX(50%)}@media (max-width:180px){a{transform:translateX(25%) !important}}</style><a href='#responsive' style='transform:translateX(50%)'></a>"
    transform_page(page, data, source)
    if browser_paint_on(page, surface, 0) != 0 or transform_pixel(surface, 30, 5) != 0xffffff or transform_pixel(surface, 130, 5) != 0x334466: panic("initial responsive transform")
    transform_hit(page, 30, 5, 0, "")
    let spare: BrowserPage
    if browser_page_allocate(&spare) == (0 as ptr<BrowserPageStorage>): panic("transform reflow storage")
    defer browser_page_free(spare.storage)
    if browser_reflow_page(page, &spare, BrowserViewport(160, 120)) != 0: panic("transform reflow failed")
    if browser_paint_on(page, surface, 0) != 0 or transform_pixel(surface, 30, 5) != 0x334466 or transform_pixel(surface, 130, 5) != 0xffffff: panic("reflow reused the previous transform")
    transform_hit(page, 30, 5, 0, "#responsive")
    transform_hit(page, 130, 5, 0, "")

fn main() -> i64:
    unsafe:
        let page: BrowserPage
        let data: ByteBuffer
        let pixels: [26400]u32
        let surface: PaintSurface = PaintSurface(&pixels[0], 220, 120, 220, 26400)
        defer bytes_free(&data)
        if browser_page_allocate(&page) == (0 as ptr<BrowserPageStorage>): return 1
        defer browser_page_free(page.storage)
        page.visual = true
        transform_translate(&page, &data, &surface)
        transform_video(&page, &data, &surface)
        transform_nested(&page, &data, &surface)
        transform_singular(&page, &data, &surface)
        transform_positioned_children(&page, &data, &surface)
        transform_fixed_through_sticky(&page, &data, &surface)
        transform_reflow(&page, &data, &surface)
    print("browser transforms ok")
    return 0
