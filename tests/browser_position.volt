use browser_controller

unsafe fn position_page(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, source: string):
    data.len = 0
    if http_append_text(data, source) < 0 or bytes_push(data, 0 as u8) < 0: panic("position fixture allocation")
    let policy: BrowserPolicy
    if browser_prepare_loaded_document(data, "position.html", page, BrowserViewport(220, 120), 0 as ptr<HttpTransfer>, &policy) != 0: panic("position fixture layout")

unsafe fn position_hit(page: ptr<BrowserPage>, x: i64, y: i64, scroll: i64, href: string):
    let target: [8193]char
    let length: i64 = browser_hit_test_view(page, scroll, x, y, page.layout_height, &target[0])
    if href == "":
        if length != -1: panic("unexpected link hit")
    elif length <= 0 or (&target[0]) as string != href: panic("wrong positioned link hit")

unsafe fn position_pixel(surface: ptr<PaintSurface>, x: i64, y: i64) -> i64:
    return (surface.pixels[y * surface.stride + x] as i64) & 0xffffff

unsafe fn position_relative(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    let source: string = "<style>body{margin:0}main{width:180px;height:70px;margin-left:10px;padding:10px;border:2px solid black;position:relative;left:5px}a{display:block;width:35px;height:18px}#relative{position:relative;inset:auto auto -8px 10%;left:20%;left:bogus;left:10% !important;background:#aa4411}#sibling{background:#115599}#after{display:block;height:12px;background:#117744}</style><main><a id='relative' href='#relative'></a><a id='sibling' href='#sibling'></a></main><a id='after' href='#after'></a>"
    position_page(page, data, source)
    if browser_find_anchor(page, "relative") != 20 or browser_find_anchor(page, "sibling") != 30 or browser_find_anchor(page, "after") != 94: panic("relative positioning changed normal flow")
    if browser_paint_on(page, surface, 0) != 0: panic("relative fixture paint")
    if position_pixel(surface, 46, 23) != 0xaa4411 or position_pixel(surface, 28, 33) != 0x115599 or position_pixel(surface, 4, 95) != 0x117744: panic("relative position paint geometry")
    position_hit(page, 46, 23, 0, "#relative")
    position_hit(page, 28, 23, 0, "")
    position_hit(page, 28, 33, 0, "#sibling")

unsafe fn position_absolute(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    let source: string = "<style>body{margin:0}main{position:relative;left:5px;width:140px;margin:10px 0 0 20px;padding:8px;border:3px solid black}div{height:48px}#under{display:block;height:16px;width:75%;background:#818181}#overlay{position:absolute;inset:25% 10px auto 25%;left:var(--left,25%);height:16px;background:#bb2211}#near{position:absolute;right:4px;bottom:2px;width:19px;height:6px;background:#336699}#hidden{display:none}#following{display:block;height:12px;background:#115522}</style><main><div><a id='under' href='#under'>Under</a><a id='overlay' href='#overlay'>Above<span id='near'></span></a><div id='hidden'><a href='#hidden' style='position:absolute;inset:0;background:red'></a></div></div></main><a id='following' href='#following'>After</a>"
    position_page(page, data, source)
    if browser_find_anchor(page, "overlay") != 29 or browser_find_anchor(page, "near") != 37 or browser_find_anchor(page, "following") != 80: panic("absolute containing block or normal flow")
    if browser_paint_on(page, surface, 0) != 0: panic("absolute fixture paint")
    if position_pixel(surface, 63, 31) == 0xbb2211 or position_pixel(surface, 134, 35) != 0xbb2211 or position_pixel(surface, 169, 38) != 0x336699 or position_pixel(surface, 176, 34) == 0xbb2211: panic("absolute position paint geometry")
    position_hit(page, 134, 35, 0, "#overlay")
    position_hit(page, 50, 23, 0, "#under")
    position_hit(page, 169, 38, 0, "#overlay")
    position_hit(page, 4, 81, 0, "#following")

unsafe fn position_flex_and_grid(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    let source: string = "<style>body{margin:0}.row{position:relative;width:120px;gap:10px;margin-bottom:8px}#flex{display:flex}#grid{display:grid;grid-template-columns:repeat(2,1fr)}.item{height:20px;background:#448855}.flex-item{flex:1}.float{position:absolute;bottom:-4px;right:5px;height:10px;width:22px;background:#991144}</style><div class='row' id='flex'><div class='item flex-item'></div><a class='float' id='flex-float' href='#flex'></a><div class='item flex-item'></div></div><div class='row' id='grid'><div class='item'></div><a class='float' id='grid-float' href='#grid'></a><div class='item'></div></div>"
    position_page(page, data, source)
    if browser_find_anchor(page, "flex-float") != 14 or browser_find_anchor(page, "grid-float") != 42: panic("absolute flex/grid item affected tracks")
    if browser_paint_on(page, surface, 0) != 0: panic("flex/grid fixture paint")
    if position_pixel(surface, 54, 2) != 0x448855 or position_pixel(surface, 59, 2) != 0xffffff or position_pixel(surface, 65, 2) != 0x448855: panic("absolute item consumed a flex gap")
    if position_pixel(surface, 54, 30) != 0x448855 or position_pixel(surface, 59, 30) != 0xffffff or position_pixel(surface, 65, 30) != 0x448855: panic("absolute item consumed a grid track")
    if position_pixel(surface, 100, 21) != 0x991144 or position_pixel(surface, 100, 49) != 0x991144: panic("positioned flex/grid paint geometry")
    position_hit(page, 100, 21, 0, "#flex")
    position_hit(page, 100, 49, 0, "#grid")

unsafe fn position_viewport(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    let source: string = "<style>body{margin:0}.high{height:200px}#viewport{position:absolute;right:10%;bottom:10%;width:25px;height:18px;background:#135799}</style><div class='high'><a id='viewport' href='#viewport'></a></div>"
    position_page(page, data, source)
    if browser_find_anchor(page, "viewport") != 90: panic("unpositioned ancestor must not contain absolute item")
    let spare: BrowserPage
    if browser_page_allocate(&spare) == (0 as ptr<BrowserPageStorage>): panic("position reflow storage")
    defer browser_page_free(spare.storage)
    if browser_reflow_page(page, &spare, BrowserViewport(220, 100)) != 0 or browser_find_anchor(page, "viewport") != 72: panic("absolute viewport did not follow height-only resize")
    if browser_paint_on(page, surface, 40) != 0 or position_pixel(surface, 180, 35) != 0x135799: panic("positioned paint did not scroll")
    position_hit(page, 180, 35, 40, "#viewport")
    position_hit(page, 180, 35, 0, "")

unsafe fn position_text(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    let source: string = "<style>body{margin:0}main{position:relative;margin-left:8px;padding-left:10px;height:60px}a{color:black;font:16px/20px monospace;text-decoration:none}#inline{position:relative;left:40px;top:6px}#badge{position:absolute;left:0;top:100%;width:30px;height:8px;background:#115599}#deferred{position:absolute;left:105px;top:5px;width:75px;height:6px}#following{display:block;height:20px}</style><main><a id='inline' href='#inline'>MMMM<span id='badge'></span></a><a id='deferred' href='#deferred'>MMMM</a><a id='following' href='#following'>More</a></main>"
    position_page(page, data, source)
    if browser_find_anchor(page, "badge") != 26 or browser_find_anchor(page, "following") != 20: panic("inline containing block or flow position")
    if browser_paint_on(page, surface, 0) != 0 or position_pixel(surface, 61, 28) != 0x115599: panic("inline positioned badge paint")
    let relative_text: bool = false
    let absolute_text: bool = false
    for y in 12..24:
        for x in 58..68:
            if position_pixel(surface, x, y) != 0xffffff: relative_text = true
        for x in 113..123:
            if position_pixel(surface, x, y) != 0xffffff: absolute_text = true
    if not relative_text or not absolute_text: panic("relative or deferred absolute text was not painted")
    position_hit(page, 61, 15, 0, "#inline")
    position_hit(page, 18, 15, 0, "")
    position_hit(page, 116, 15, 0, "#deferred")

unsafe fn position_stretch(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    let source: string = "<style>body{margin:0;--edge:4px}main{position:relative;width:80px;height:40px;margin:10px}a{position:absolute}#fill{inset:calc(1px - 5%) 8px 6px calc(2px - var(--edge));background:#558866}#center{inset:0;margin:auto;width:30px;height:10px; background:#7755aa}</style><main><a id='fill' href='#fill'></a><a id='center' href='#center'></a></main>"
    position_page(page, data, source)
    if browser_paint_on(page, surface, 0) != 0: panic("stretched absolute fixture paint")
    if position_pixel(surface, 8, 9) != 0x558866 or position_pixel(surface, 81, 43) != 0x558866 or position_pixel(surface, 82, 43) != 0xffffff or position_pixel(surface, 81, 44) != 0xffffff: panic("opposite insets did not stretch auto dimensions")
    if position_pixel(surface, 35, 25) != 0x7755aa or position_pixel(surface, 34, 25) != 0x558866: panic("opposite insets did not center auto margins")
    position_hit(page, 8, 9, 0, "#fill")
    position_hit(page, 81, 44, 0, "")
    position_hit(page, 35, 25, 0, "#center")

unsafe fn position_media(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    let source: string = "<style>body{margin:0}video{position:absolute;left:20px;top:20px;width:75px;height:45px}a{position:absolute;left:50px;top:15px;width:30px;height:30px;background:#557733}</style><video></video><a href='#cover'></a>"
    position_page(page, data, source)
    if browser_paint_on(page, surface, 0) != 0 or position_pixel(surface, 25, 25) != 0x101827 or position_pixel(surface, 55, 25) != 0x557733: panic("positioned video fixture paint")
    if browser_video_hit(page, 25, 25) < 0 or browser_video_hit(page, 5, 5) >= 0: panic("positioned video hit geometry")
    if browser_video_hit(page, 55, 25) >= 0: panic("video underneath a positioned link received its hit")
    position_hit(page, 55, 25, 0, "#cover")

unsafe fn position_fixed_scroll(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    let source: string = "<style>body{margin:0}main{position:relative;left:15px;top:10px;width:70px;height:42px;margin-left:20px}#fixed{position:fixed;right:10%;bottom:10%;width:40px;height:20px;background:#1166aa}#fixed::after{content:'';display:block;margin-top:19px;width:20px;height:6px;background:#aa4488}#badge{position:absolute;top:2px;left:3px;width:8px;height:6px;background:#227744}#outside{position:fixed;top:390px;height:20px}#after{display:block;width:55px;height:14px;background:#664488}#tail{height:250px;width:20px}</style><main><a id='fixed' href='#fixed'><span id='badge'></span></a><div id='outside'>Outside</div></main><a id='after' href='#after'></a><div id='tail'></div>"
    position_page(page, data, source)
    if browser_find_anchor(page, "after") != 42 or page.document_height != 306: panic("fixed changed document flow or scroll extent")
    if browser_find_anchor(page, "fixed") != -1 or browser_find_anchor(page, "badge") != -1: panic("fixed targets cannot be scrolled into view")
    for scroll in 0..3:
        let offset: i64 = scroll * 35
        if browser_paint_on(page, surface, offset) != 0 or position_pixel(surface, 183, 97) != 0x1166aa or position_pixel(surface, 162, 93) != 0x227744 or position_pixel(surface, 163, 110) != 0xaa4488: panic("fixed subtree did not stay in the viewport")
        position_hit(page, 183, 97, offset, "#fixed")
        position_hit(page, 162, 93, offset, "#fixed")
        position_hit(page, 163, 110, offset, "#fixed")
    position_hit(page, 8, 45, 0, "#after")
    position_hit(page, 8, 10, 35, "#after")
    position_hit(page, 8, 45, 35, "")
    let scroll_state: PaintScrollState
    scroll_state.max_offset = paint_scroll_max(page.document_height, page.layout_height)
    scroll_state.offset = 70
    if not browser_update_fragment(page, "position.html#badge", 13): panic("fixed anchor URL did not update")
    browser_scroll_to_fragment(page, &scroll_state)
    if scroll_state.offset != 70: panic("fixed anchor changed the page scroll position")
    if not browser_update_fragment(page, "position.html#after", 13): panic("ordinary anchor URL did not update")
    browser_scroll_to_fragment(page, &scroll_state)
    if scroll_state.offset != 42: panic("ordinary anchor no longer updates the page scroll position")
    let spare: BrowserPage
    if browser_page_allocate(&spare) == (0 as ptr<BrowserPageStorage>): panic("fixed reflow storage")
    defer browser_page_free(spare.storage)
    let resized: PaintSurface = surface[0]
    resized.height = 100
    if browser_reflow_page(page, &spare, BrowserViewport(220, 100)) != 0: panic("fixed fixture height reflow")
    if browser_paint_on(page, &resized, 70) != 0 or position_pixel(&resized, 183, 76) != 0x1166aa or position_pixel(&resized, 183, 94) != 0xffffff: panic("fixed did not follow height-only resize")
    position_hit(page, 183, 76, 70, "#fixed")
    position_hit(page, 183, 94, 70, "")
    if browser_reflow_page(page, &spare, BrowserViewport(190, 100)) != 0: panic("fixed fixture width reflow")
    resized.width = 190
    if browser_paint_on(page, &resized, 70) != 0 or position_pixel(&resized, 160, 76) != 0x1166aa or position_pixel(&resized, 183, 76) != 0xffffff: panic("fixed did not follow width resize")
    position_hit(page, 160, 76, 70, "#fixed")
    position_hit(page, 183, 76, 70, "")

unsafe fn position_sticky_scroll(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    let source: string = "<style>body{margin:0}#lead{height:32px}main{height:130px;padding:4px;border:2px solid black}#gap{height:30px}#sticky{position:sticky;display:block;top:10%;width:60px;height:20px;margin-bottom:4px;background:#aa4422}#child{position:absolute;top:2px;left:3px;width:8px;height:6px;background:#227744}#after{display:block;margin-left:70px;height:10px;background:#225599}#tail{height:190px;width:8px}</style><div id='lead'></div><main><div id='gap'></div><a id='sticky' href='#sticky'><span id='child'></span></a><a id='after' href='#after'></a></main><div id='tail'></div>"
    position_page(page, data, source)
    if browser_find_anchor(page, "sticky") != 68 or browser_find_anchor(page, "after") != 92 or page.document_height != 364: panic("sticky changed document geometry")
    let offsets: [4]i64 = [0, 25, 80, 139]
    let tops: [4]i64 = [68, 43, 12, 5]
    for i in 0..4:
        let scroll: i64 = offsets[i]
        let top: i64 = tops[i]
        if browser_paint_on(page, surface, scroll) != 0 or position_pixel(surface, 50, top - 1) == 0xaa4422 or position_pixel(surface, 50, top) != 0xaa4422 or position_pixel(surface, 11, top + 4) != 0x227744 or position_pixel(surface, 50, top + 20) == 0xaa4422: panic("sticky box or child painted outside expected scroll position")
        position_hit(page, 50, top, scroll, "#sticky")
        position_hit(page, 11, top + 4, scroll, "#sticky")
        position_hit(page, 50, top + 20, scroll, "")
    if browser_paint_on(page, surface, 166) != 0 or position_pixel(surface, 50, 12) == 0xaa4422: panic("sticky failed to leave the viewport with its container")
    position_hit(page, 50, 12, 166, "")
    position_hit(page, 50, 12, 80, "#sticky")
    let spare: BrowserPage
    if browser_page_allocate(&spare) == (0 as ptr<BrowserPageStorage>): panic("sticky reflow storage")
    defer browser_page_free(spare.storage)
    if browser_reflow_page(page, &spare, BrowserViewport(220, 100)) != 0: panic("sticky fixture height reflow")
    let resized: PaintSurface = surface[0]
    resized.height = 100
    if browser_paint_on(page, &resized, 80) != 0 or position_pixel(&resized, 50, 9) == 0xaa4422 or position_pixel(&resized, 50, 10) != 0xaa4422: panic("sticky viewport inset did not follow relayout")
    position_hit(page, 50, 10, 80, "#sticky")

unsafe fn position_sticky_bottom(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    let source: string = "<style>body{margin:0}#lead{height:120px}main{height:160px}#gap{height:95px}#bottom{position:sticky;display:block;bottom:10px;width:50px;height:20px;margin-top:4px;background:#337744}#tail{height:180px}</style><div id='lead'></div><main><div id='gap'></div><a id='bottom' href='#bottom'></a></main><div id='tail'></div>"
    position_page(page, data, source)
    if browser_paint_on(page, surface, 0) != 0 or position_pixel(surface, 40, 90) != 0xffffff: panic("bottom sticky escaped its containing block")
    position_hit(page, 40, 90, 0, "")
    let offsets: [3]i64 = [30, 60, 140]
    let tops: [3]i64 = [94, 90, 79]
    for i in 0..3:
        let top: i64 = tops[i]
        if browser_paint_on(page, surface, offsets[i]) != 0 or position_pixel(surface, 40, top - 1) != 0xffffff or position_pixel(surface, 40, top) != 0x337744: panic("bottom sticky did not respect viewport or containing start")
        position_hit(page, 40, top - 1, offsets[i], "")
        position_hit(page, 40, top, offsets[i], "#bottom")
    position_page(page, data, "<style>body{margin:0}main{height:400px}#lead{height:80px}a{display:block;position:sticky;top:10px;bottom:20px;left:80px;width:50px;height:150px;background:#337744}</style><main><div id='lead'></div><a href='#tall'></a></main>")
    if browser_paint_on(page, surface, 25) != 0 or position_pixel(surface, 40, 9) != 0xffffff or position_pixel(surface, 40, 10) != 0x337744 or position_pixel(surface, 90, 10) != 0xffffff: panic("tall sticky view rectangle or vertical-only fallback")
    position_hit(page, 40, 9, 25, "")
    position_hit(page, 40, 10, 25, "#tall")
    position_hit(page, 90, 10, 25, "")

unsafe fn position_fixed_media(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    let source: string = "<style>body{margin:0}main{height:280px}video{position:fixed;left:160px;top:18px;width:40px;height:22px}a{position:fixed;top:17px;left:180px;width:25px;height:25px;background:#557733}</style><main></main><video></video><a href='#cover'></a>"
    position_page(page, data, source)
    for i in 0..3:
        let scroll: i64 = i * 50
        if browser_paint_on(page, surface, scroll) != 0 or position_pixel(surface, 163, 23) != 0x101827 or position_pixel(surface, 181, 23) != 0x557733: panic("fixed video and overlay did not paint")
        if browser_video_hit_view(page, scroll, 163, 23, 120) <= 0 or browser_video_hit_view(page, scroll, 181, 23, 120) >= 0 or browser_video_hit_view(page, scroll, 158, 23, 120) >= 0: panic("fixed video did not follow scroll-aware hit or occlusion")
        position_hit(page, 181, 23, scroll, "#cover")
    position_page(page, data, "<style>body{margin:0}main{height:280px}</style><main></main><video></video><a href='#cover'></a>")
    if browser_paint_on(page, surface, 100) != 0 or position_pixel(surface, 163, 23) != 0xffffff: panic("fixed scroll geometry leaked to the next page")
    if browser_video_hit_view(page, 100, 163, 23, 120) >= 0: panic("fixed video hit leaked to the next page")
    position_page(page, data, "<style>body{margin:0}video{position:fixed;bottom:8px;width:40px;height:22px}</style><video></video>")
    if page.document_height != 0 or browser_paint_on(page, surface, 0) != 0 or position_pixel(surface, 10, 93) != 0x101827: panic("fixed-only page geometry")
    if browser_video_hit_view(page, 0, 10, 93, 120) <= 0: panic("fixed video hit depends on document height")

unsafe fn position_fixed_grid_stacking(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<PaintSurface>):
    let source: string = "<style>body{margin:0}main{display:grid;grid-template-columns:120px;grid-template-rows:25px;height:220px}a{display:block}#row{background:red}#toolbar{position:fixed;left:10px;top:6px;width:30px;height:20px;transform:translateX(40px);z-index:2}#toolbar::after{content:'';display:block;width:30px;height:20px;background:blue}#cover{position:fixed;left:30px;top:0;width:60px;height:30px;z-index:1;background:green}</style><main><a id='toolbar' href='#toolbar'></a><a id='row' href='#row'></a></main><a id='cover' href='#cover'></a>"
    position_page(page, data, source)
    if browser_paint_on(page, surface, 0) != 0 or position_pixel(surface, 10, 12) != 0xff0000: panic("fixed toolbar consumed a grid track")
    position_hit(page, 10, 12, 0, "#row")
    if browser_paint_on(page, surface, 50) != 0: panic("fixed stacking paint")
    if position_pixel(surface, 10, 12) != 0xffffff or position_pixel(surface, 52, 12) != 0x0000ff or position_pixel(surface, 85, 12) != 0x008000: panic("fixed, transformed pseudo and z-index must share screen geometry")
    position_hit(page, 10, 12, 50, "")
    position_hit(page, 52, 12, 50, "#toolbar")
    position_hit(page, 85, 12, 50, "#cover")

unsafe fn position_grid_track_overflow(page: ptr<BrowserPage>, data: ptr<ByteBuffer>):
    let source: string = "<style>body{margin:0}main{display:grid;position:relative;top:10px;height:20px;grid-template-rows:repeat(8,100px);row-gap:5px}aside{display:grid;position:fixed;height:20px;grid-template-rows:repeat(8,200px)}footer{height:5px}</style><main></main><footer id='after'></footer><aside></aside>"
    position_page(page, data, source)
    if browser_find_anchor(page, "after") != 20 or page.document_height != 845: panic("empty tracks must extend scroll range, not normal flow or fixed overflow")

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
        position_relative(&page, &data, &surface)
        position_absolute(&page, &data, &surface)
        position_flex_and_grid(&page, &data, &surface)
        position_viewport(&page, &data, &surface)
        position_text(&page, &data, &surface)
        position_stretch(&page, &data, &surface)
        position_media(&page, &data, &surface)
        position_fixed_scroll(&page, &data, &surface)
        position_sticky_scroll(&page, &data, &surface)
        position_sticky_bottom(&page, &data, &surface)
        position_fixed_media(&page, &data, &surface)
        position_grid_track_overflow(&page, &data)
        position_fixed_grid_stacking(&page, &data, &surface)
    print("browser positioning ok")
    return 0
