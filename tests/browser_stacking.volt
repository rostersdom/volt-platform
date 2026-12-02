use browser_controller

unsafe fn stacking_load(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, source: string):
    data.len = 0
    if http_append_text(data, source) < 0 or bytes_push(data, 0 as u8) < 0: panic("stacking fixture allocation")
    let policy: BrowserPolicy
    if browser_prepare_loaded_document(data, "stacking.html", page, BrowserViewport(160, 100), 0 as ptr<HttpTransfer>, &policy) != 0: panic("stacking fixture layout")

unsafe fn stacking_check(page: ptr<BrowserPage>, surface: ptr<PaintSurface>, x: i64, y: i64, color: i64, href: string):
    if ((surface.pixels[y * surface.stride + x] as i64) & 0xffffff) != color:
        print("wrong stacking color", x, y)
        panic("stacking pixel")
    let target: [8193]char
    let length: i64 = browser_hit_test_view(page, 0, x, y, 100, &target[0])
    if href == "":
        if length != -1: panic("unexpected stacking link")
    elif length <= 0 or (&target[0]) as string != href: panic("wrong stacking link")

unsafe fn stacking_siblings(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    stacking_load(page, data, "<style>body{margin:0}a{position:absolute;top:10px;width:50px;height:20px}#high{left:0;--level:+7;z-index:var(--level) !important;z-index:0;background:#117744}#tie{left:35px;z-index:+7;z-index:8.5;background:#2255cc}#low{left:10px;z-index:3;background:#bb3322}</style><a id='high' href='#high'></a><a id='tie' href='#tie'></a><a id='low' href='#low' style='z-index:2px'></a>")
    if browser_paint_on(page, surface, 0) != 0: panic("stacking fixture paint")
    stacking_check(page, surface, 20, 15, 0x117744, "#high")
    stacking_check(page, surface, 42, 15, 0x2255cc, "#tie")
    stacking_check(page, surface, 75, 15, 0x2255cc, "#tie")

unsafe fn stacking_layers(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    stacking_load(page, data, "<style>body{margin:0}section{position:relative;z-index:0;width:145px;height:23px;background:#445577}a{position:absolute;top:4px;height:13px}#near{left:10px;width:75px;z-index:-2;background:#aa3311}#far{left:0;width:130px;z-index:-99999999999999;background:#992266}#flow{position:static;display:block;width:20px;height:12px;z-index:2147483647;background:#2255aa}#zero{left:55px;width:45px;z-index:0;background:#666622}#auto{left:70px;width:45px;z-index:auto;background:#228844}</style><section><a id='near' href='#near'></a><a id='far' href='#far'></a><a id='flow' href='#flow'></a><a id='zero' href='#zero'></a><a id='auto' href='#auto'></a></section>")
    if browser_paint_on(page, surface, 0) != 0: panic("stacking layers paint")
    stacking_check(page, surface, 5, 6, 0x2255aa, "#flow")
    stacking_check(page, surface, 15, 6, 0x2255aa, "#flow")
    stacking_check(page, surface, 25, 6, 0xaa3311, "#near")
    stacking_check(page, surface, 60, 6, 0x666622, "#zero")
    stacking_check(page, surface, 90, 6, 0x228844, "#auto")
    stacking_check(page, surface, 120, 6, 0x992266, "#far")
    stacking_check(page, surface, 140, 6, 0x445577, "")

unsafe fn stacking_escape(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    stacking_load(page, data, "<style>body{margin:0}main{position:relative;z-index:0;width:90px;height:60px}a{position:absolute;left:0;top:30px;height:20px;width:80px}#inner{z-index:inherit;background:#119955}main div{z-index:6}#outer{z-index:1;background:#991155}@supports(z-index:-2){main{z-index:unset}}</style><main><div><a id='inner' href='#inner'></a></div></main><a id='outer' href='#outer'></a>")
    if browser_paint_on(page, surface, 0) != 0: panic("stacking escape paint")
    stacking_check(page, surface, 10, 35, 0x119955, "#inner")

unsafe fn stacking_isolation(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    stacking_load(page, data, "<style>body{margin:0}#group{position:relative;z-index:0;width:95px;height:45px;background:#445577}#group::before,#group::after{content:'';display:block;width:95px;height:10px}#group::before{background:#885511}#group::after{background:#993366}#inner{position:absolute;inset:0;width:90px;height:28px;z-index:999;background:#cc3111}#mask{position:absolute;width:65px;height:35px;left:20px;top:4px;z-index:1;background:#114477}</style><div id='group'><a id='inner' href='#inner'></a></div><a id='mask' href='#mask'></a>")
    if browser_paint_on(page, surface, 0) != 0: panic("stacking isolation paint")
    stacking_check(page, surface, 5, 13, 0xcc3111, "#inner")
    stacking_check(page, surface, 25, 13, 0x114477, "#mask")
    stacking_check(page, surface, 92, 4, 0x885511, "")
    stacking_check(page, surface, 92, 13, 0x993366, "")

unsafe fn stacking_interleave(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    stacking_load(page, data, "<style>body{margin:0}#slot{position:relative;z-index:0;width:100px}#slot::before,#slot::after{content:'';display:block;width:50px;height:12px;background:#882244}#slot::after{background:#227755}div{height:5px}div::after{content:'';display:block;width:80px;height:14px;background:#294466}#child{position:relative;z-index:0;width:30px}</style><a id='slot' href='#slot'><div id='child'></div></a>")
    if browser_paint_on(page, surface, 0) != 0: panic("stacking interleave paint")
    stacking_check(page, surface, 10, 4, 0x882244, "#slot")
    stacking_check(page, surface, 40, 20, 0x294466, "#slot")
    stacking_check(page, surface, 40, 24, 0x294466, "#slot")
    stacking_check(page, surface, 60, 24, 0x294466, "#slot")
    stacking_check(page, surface, 40, 28, 0x227755, "#slot")
    let child: i64 = browser_find_hit(page, 0, 40, 24, 100, 0 as ptr<char>)
    let origin: i64 = browser_find_hit(page, 0, 40, 28, 100, 0 as ptr<char>)
    if child < 1 or origin < 1 or not html_name_equal(page.source, &page.nodes[child], "div") or not html_name_equal(page.source, &page.nodes[origin], "a"): panic("generated hit left its originating element")

unsafe fn stacking_text(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    stacking_load(page, data, "<style>body{margin:0}main{position:relative;z-index:0}a{display:block;text-decoration:none}#text{font:20px/24px monospace;color:black;width:140px;height:8px}#mask{width:48px;height:24px;background:#115599}</style><main><a id='text' href='#text'>MMMMMMMM</a><a id='mask' href='#mask'></a></main>")
    if browser_paint_on(page, surface, 0) != 0: panic("stacking text paint")
    let ink: bool = false
    for y in 8..24:
        for x in 0..48:
            if ((surface.pixels[y * surface.stride + x] as i64) & 0xffffff) != 0x115599: panic("text escaped overlap with later box")
        for x in 48..92:
            if ((surface.pixels[y * surface.stride + x] as i64) & 0xffffff) < 0x808080: ink = true
    if not ink: panic("uncovered text missing under stacking")
    stacking_check(page, surface, 10, 13, 0x115599, "#mask")
    let target: [8193]char
    if browser_hit_test_view(page, 0, 68, 13, 100, &target[0]) <= 0 or (&target[0]) as string != "#text": panic("uncovered overflowing text not clickable")

unsafe fn stacking_video(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    stacking_load(page, data, "<style>body{margin:0}video,a{position:absolute;top:10px;height:45px;width:75px}#above{left:0;z-index:2;background:#223344}#below{left:25px;z-index:1;background:#993366}a{left:50px;height:35px;background:#557733;z-index:1}</style><video id='above'></video><video id='below'></video><a href='#cover'></a>")
    if browser_paint_on(page, surface, 0) != 0: panic("stacking video paint")
    let above: i64 = browser_video_hit(page, 5, 28)
    let below: i64 = browser_video_hit(page, 85, 52)
    if above < 0 or below < 0 or below == above or browser_video_hit(page, 45, 28) != above or browser_video_hit(page, 55, 28) != above or browser_video_hit(page, 85, 28) >= 0: panic("stacked video hit order")
    stacking_check(page, surface, 55, 12, 0x223344, "")
    stacking_check(page, surface, 85, 52, 0x993366, "")
    stacking_check(page, surface, 85, 28, 0x557733, "#cover")

unsafe fn stacking_reflow(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    stacking_load(page, data, "<style>body{margin:0}a{position:absolute;left:0;top:10px;width:50px;height:20px}#wide{background:#227744;z-index:6}#fallback{background:#883377}@media(max-width:130px){#wide{z-index:auto}}</style><a id='wide' href='#wide'></a><a id='fallback' href='#fallback'></a>")
    let spare: BrowserPage
    if browser_page_allocate(&spare) == (0 as ptr<BrowserPageStorage>): panic("stacking reflow storage")
    defer browser_page_free(spare.storage)
    for step in 0..3:
        if step == 1 and browser_reflow_page(page, &spare, BrowserViewport(120, 100)) != 0: panic("stacking reflow to default")
        if step == 2 and browser_reflow_page(page, &spare, BrowserViewport(160, 100)) != 0: panic("stacking reflow to layered")
        if browser_paint_on(page, surface, 0) != 0: panic("stacking reflow paint")
        if step == 1: stacking_check(page, surface, 5, 15, 0x883377, "#fallback")
        else: stacking_check(page, surface, 5, 15, 0x227744, "#wide")

unsafe fn stacking_implicit_contexts(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    stacking_load(page, data, "<style>body{margin:0}main{position:relative;height:30px}.group{width:80px;height:30px}#transform{transform:translateX(10px)}#sticky{position:sticky;top:5px}#fixed{position:fixed;top:60px;left:0}a{position:absolute;left:0;top:0;width:70px;height:20px;z-index:100;background:green}.cover{left:20px;width:30px;z-index:1;background:blue}#sticky-cover{top:30px}#fixed-cover{position:fixed;top:60px}@media(max-width:130px){#transform{transform:none}}</style><main><div id='transform' class='group'><a href='#transformed'></a></div><a class='cover' href='#above-transform'></a></main><div id='sticky' class='group'><a href='#sticky'></a></div><a id='sticky-cover' class='cover' href='#above-sticky'></a><div id='fixed' class='group'><a href='#fixed'></a></div><a id='fixed-cover' class='cover' href='#above-fixed'></a>")
    if browser_paint_on(page, surface, 0) != 0: panic("implicit contexts paint")
    stacking_check(page, surface, 24, 4, 0x0000ff, "#above-transform")
    stacking_check(page, surface, 56, 4, 0x008000, "#transformed")
    stacking_check(page, surface, 24, 34, 0x0000ff, "#above-sticky")
    stacking_check(page, surface, 56, 34, 0x008000, "#sticky")
    stacking_check(page, surface, 24, 64, 0x0000ff, "#above-fixed")
    stacking_check(page, surface, 56, 64, 0x008000, "#fixed")
    let spare: BrowserPage
    if browser_page_allocate(&spare) == (0 as ptr<BrowserPageStorage>): panic("implicit contexts reflow storage")
    defer browser_page_free(spare.storage)
    if browser_reflow_page(page, &spare, BrowserViewport(120, 100)) != 0 or browser_paint_on(page, surface, 0) != 0: panic("implicit contexts recascade")
    stacking_check(page, surface, 24, 4, 0x008000, "#transformed")

unsafe fn stacking_unrelated_context(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    stacking_load(page, data, "<style>body{margin:0}video{position:absolute;top:0;left:0;width:60px;height:30px}a{display:block;width:40px;height:20px;background:blue}aside{margin-top:200px;height:12px}@media(max-width:150px){aside{transform:translateX(1px)}}</style><video></video><a href='#normal'></a><aside></aside>")
    let spare: BrowserPage
    if browser_page_allocate(&spare) == (0 as ptr<BrowserPageStorage>): panic("unrelated context reflow storage")
    defer browser_page_free(spare.storage)
    for i in 0..3:
        let width: i64 = 160
        if i == 1: width = 140
        if browser_reflow_page(page, &spare, BrowserViewport(width, 100)) != 0 or browser_paint_on(page, surface, 0) != 0: panic("unrelated context reflow")
        stacking_check(page, surface, 5, 5, 0x0000ff, "#normal")
        if browser_video_hit(page, 5, 5) >= 0 or browser_video_hit(page, 50, 5) <= 0: panic("unrelated context changed video hits")
    stacking_load(page, data, "<style>body{margin:0}a{display:block;width:40px;height:20px}#fixed{position:fixed;top:20px;left:0;background:lime}#moved{background:green;transform:translate(40px,10px)}#flow{width:100px;background:blue}</style><a id='fixed' href='#fixed'></a><a id='moved' href='#moved'></a><a id='flow' href='#flow'></a>")
    if browser_paint_on(page, surface, 0) != 0: panic("zero-level context paint")
    stacking_check(page, surface, 5, 25, 0x00ff00, "#fixed")
    stacking_check(page, surface, 45, 15, 0x008000, "#moved")
    stacking_check(page, surface, 45, 25, 0x0000ff, "#flow")

fn main() -> i64:
    unsafe:
        let page: BrowserPage
        let data: ByteBuffer
        let pixels: [16000]u32
        let surface: PaintSurface = PaintSurface(&pixels[0], 160, 100, 160, 16000)
        defer bytes_free(&data)
        if browser_page_allocate(&page) == (0 as ptr<BrowserPageStorage>): return 1
        defer browser_page_free(page.storage)
        page.visual = true
        stacking_siblings(&page, &data, &surface)
        stacking_layers(&page, &data, &surface)
        stacking_escape(&page, &data, &surface)
        stacking_isolation(&page, &data, &surface)
        stacking_interleave(&page, &data, &surface)
        stacking_text(&page, &data, &surface)
        stacking_video(&page, &data, &surface)
        stacking_reflow(&page, &data, &surface)
        stacking_implicit_contexts(&page, &data, &surface)
        stacking_unrelated_context(&page, &data, &surface)
    print("browser stacking ok")
    return 0
