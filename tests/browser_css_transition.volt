use browser_controller

unsafe fn transition_load(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, html: string):
    data.len = 0
    if http_append_text(data, html) < 0 or bytes_push(data, 0 as u8) < 0: panic("transition fixture data")
    if browser_prepare_document(data, "transition.html", page, 100) != 0: panic("transition fixture layout")

unsafe fn transition_node(page: ptr<BrowserPage>, id: string) -> i64:
    for i in 1..page.node_count:
        let attr: i64 = css_find_html_attribute(page.source, &page.nodes[i], page.attributes, "id")
        if attr >= 0 and css_range_equal(page.source, page.attributes[attr].value_start, page.attributes[attr].value_length, id): return i
    panic("missing transition fixture node")
    return -1

unsafe fn transition_pixel(page: ptr<BrowserPage>, pixels: ptr<u32>, node: i64) -> i64:
    let box: ptr<CssLayoutBox> = &page.boxes[node]
    return (pixels[(box.y + 2) * 100 + box.x + box.width - 3] as i64) & 0xffffff

unsafe fn transition_frame(surface: ptr<char>, page: ptr<BrowserPage>, elapsed: i64) -> i64:
    let next: i64 = 0
    if browser_draw_document_at(surface, page, BrowserRect(0, 0, 100, 180), 1, elapsed, &next) != 0: panic("transition fixture paint")
    cairo_surface_flush(surface)
    return next

unsafe fn transition_from_inherited_paint(page: ptr<BrowserPage>, spare: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<char>, pixels: ptr<u32>):
    transition_load(page, data, "<style>body{margin:0}main{color:red;transition:color 1s linear}div{height:20px;border:2px solid currentcolor}@media(max-width:80px){main{color:blue}}@media(max-width:60px){div{color:lime;transition:color 1s linear}.same{color:blue}}</style><main><div></div><div class='same'></div></main>")
    if browser_reflow_page_at(page, spare, BrowserViewport(70, 180), 100) != 0: panic("parent color transition reflow")
    # No paint at 600ms before the second reflow: use the live inherited color, not a cached frame.
    if browser_reflow_page_at(page, spare, BrowserViewport(50, 180), 600) != 0: panic("child color transition reflow")
    if transition_frame(surface, page, 600) != 616 or pixels[105] != 0xff800080 as u32 or pixels[2505] != 0xff800080 as u32: panic("child transition jumped from the visible inherited color")
    if transition_frame(surface, page, 1100) != 1116 or pixels[105] != 0xff408040 as u32 or pixels[2505] != 0xff4000c0 as u32: panic("child transition did not interpolate from the visible inherited color")
    if transition_frame(surface, page, 1600) != 0 or pixels[105] != 0xff00ff00 as u32 or pixels[2505] != 0xff0000ff as u32: panic("child transition did not reach its explicit color")

fn main() -> i64:
    unsafe:
        let page: BrowserPage
        let spare: BrowserPage
        let data: ByteBuffer
        defer bytes_free(&data)
        if browser_page_allocate(&page) == (0 as ptr<BrowserPageStorage>): return 1
        defer browser_page_free(page.storage)
        if browser_page_allocate(&spare) == (0 as ptr<BrowserPageStorage>): return 1
        defer browser_page_free(spare.storage)
        page.visual = true
        let pixels: [18000]u32
        let surface: ptr<char> = cairo_image_surface_create_for_data((&pixels[0]) as ptr<char>, CAIRO_ARGB32, 100, 180, 400)
        defer cairo_surface_destroy(surface)

        transition_load(&page, &data, "<style>body{margin:0}div{width:40px;height:20px;background:red}@supports (transition: 1s/*time*/linear color, background-color .5s -100ms ease-in) and (transition-property: color,background-color) and (transition-duration: .5s,250ms) and (transition-delay: -1ms,1s) and (transition-timing-function: ease-in-out,linear){div{background:blue;transition:all 1s}}@supports (transition: all -1s) or (transition-property:none,color) or (transition: color 1s, background-color 2s, all 3s) or (transition: color 1s linear linear){div{background:green}}</style><div id='tile'></div>")
        let tile: i64 = transition_node(&page, "tile")
        if transition_frame(surface, &page, 0) != 0 or transition_pixel(&page, &pixels[0], tile) != 0x0000ff: panic("transition grammar or initial paint")

        let fixture: string = "<style>body{margin:0}div{width:40px;height:20px;background:red;transition:background-color 1s linear 200ms}@media(max-width:80px){div{background:blue;width:60px}}</style><div id='tile'></div>"
        transition_load(&page, &data, fixture)
        tile = transition_node(&page, "tile")
        if transition_frame(surface, &page, 100) != 0 or transition_pixel(&page, &pixels[0], tile) != 0xff0000: panic("initial style should not transition")
        if browser_reflow_page_at(&page, &spare, BrowserViewport(70, 180), WEB_ANIMATION_NO_TRANSITION) != 0 or transition_frame(surface, &page, 0) != 0 or transition_pixel(&page, &pixels[0], tile) != 0x0000ff: panic("initial window fit should not transition")
        transition_load(&page, &data, fixture)
        if browser_relayout_at(&page, &spare, BrowserViewport(70, 180), 0 as ptr<CssTextOverrides>, 100) != 0: panic("transition media recascade failed")
        let geometry: ptr<CssLayoutBox> = page.boxes
        let runs: ptr<CssFlowFragment> = page.fragments
        let styles: ptr<BrowserStyle> = buffer_data(&page.storage.visual.styles)
        if styles[tile].background != 0x0000ff or page.boxes[tile].width != 60: panic("new styles and geometry should commit before first transition frame")
        if transition_frame(surface, &page, 100) != 300 or transition_pixel(&page, &pixels[0], tile) != 0xff0000: panic("transition delay did not hold and schedule the start value")
        if transition_frame(surface, &page, 800) != 816 or transition_pixel(&page, &pixels[0], tile) != 0x800080: panic("transition failed to interpolate background pixels")
        if transition_frame(surface, &page, 1295) != 1300: panic("transition missed its end deadline")
        if transition_frame(surface, &page, 1300) != 0 or transition_pixel(&page, &pixels[0], tile) != 0x0000ff: panic("transition did not retire at its target")
        if page.boxes != geometry or page.fragments != runs or styles[tile].background != 0x0000ff: panic("transition sampling changed committed layout or style")

        transition_load(&page, &data, "<style>body{margin:0;font:bold 36px monospace}a{display:block;width:68px;height:48px;color:red;background:transparent;--motion:all 1s linear;transition:var(--motion);transition-property:all,background;transition-duration:1s,2s;transition-delay:0ms,-500ms;transition-timing-function:linear}b{color:black}@media(max-width:80px){a{color:blue!important;background:red;width:69px}}</style><a href='#target' id='tile'><span>█</span><b>X</b></a>")
        tile = transition_node(&page, "tile")
        if browser_relayout_at(&page, &spare, BrowserViewport(70, 180), 0 as ptr<CssTextOverrides>, 0) != 0: panic("longhand media recascade")
        if transition_frame(surface, &page, 500) != 516 or transition_pixel(&page, &pixels[0], tile) != 0xff7f7f or page.boxes[tile].width != 69: panic("all, last property match, negative delay, or alpha interpolation")
        let purple: bool = false
        let black: bool = false
        for i in 0..4800:
            if pixels[i] == 0xff800080 as u32: purple = true
            if pixels[i] == 0xff000000 as u32: black = true
        if not purple or not black: panic("inherited animated text or explicit text color not painted")
        let target: [8193]char
        if browser_hit_test(&page, 0, 65, 10, &target[0]) <= 0 or (&target[0]) as string != "#target": panic("transition changed link hit geometry")

        transition_load(&page, &data, "<style>body{margin:0}div{height:20px;background:red}@media(max-width:80px){div{background:blue}}@media(max-width:72px){div{width:68px}}@media(max-width:60px){div{background:lime}}@media(max-width:40px){div{transition-property:none!important}}</style><div id='tile' style='--motion:background-color 1s linear;transition:var(--motion)'></div>")
        tile = transition_node(&page, "tile")
        if browser_relayout_at(&page, &spare, BrowserViewport(70, 180), 0 as ptr<CssTextOverrides>, 100) != 0: panic("first target recascade")
        if browser_reflow_page_at(&page, &spare, BrowserViewport(71, 180), 200) != 0: panic("same media resize")
        if browser_reflow_page_at(&page, &spare, BrowserViewport(75, 180), 300) != 0: panic("media recascade with the same colors")
        if transition_frame(surface, &page, 350) != 366 or transition_pixel(&page, &pixels[0], tile) != 0xbf0040: panic("unchanged target restarted transition")
        if browser_relayout_at(&page, &spare, BrowserViewport(100, 180), 0 as ptr<CssTextOverrides>, 350) != 0: panic("reverse recascade")
        if transition_frame(surface, &page, 350) != 366 or transition_pixel(&page, &pixels[0], tile) != 0xbf0040: panic("reversal jumped instead of taking over the current value")
        if transition_frame(surface, &page, 475) != 491 or transition_pixel(&page, &pixels[0], tile) != 0xdf0020: panic("reversal did not shorten its duration")
        if transition_frame(surface, &page, 600) != 0 or transition_pixel(&page, &pixels[0], tile) != 0xff0000: panic("shortened reversal end")
        if browser_relayout_at(&page, &spare, BrowserViewport(70, 180), 0 as ptr<CssTextOverrides>, 700) != 0: panic("second target recascade")
        if browser_relayout_at(&page, &spare, BrowserViewport(50, 180), 0 as ptr<CssTextOverrides>, 1200) != 0: panic("third target recascade")
        if transition_frame(surface, &page, 1200) != 1216 or transition_pixel(&page, &pixels[0], tile) != 0x800080: panic("interruption should use the sampled color, even without a preceding paint")
        if transition_frame(surface, &page, 1700) != 1716 or transition_pixel(&page, &pixels[0], tile) != 0x408040: panic("third target did not use the full duration")
        if browser_relayout_at(&page, &spare, BrowserViewport(30, 180), 0 as ptr<CssTextOverrides>, 1800) != 0: panic("disable transition recascade")
        if transition_frame(surface, &page, 1800) != 0 or transition_pixel(&page, &pixels[0], tile) != 0x00ff00: panic("transition-property:none should cancel a running transition")

        transition_load(&page, &data, "<style>body{margin:0}div{height:20px;background:red;transition-delay:50ms}@media(max-width:80px){div{background:blue}}</style><div id='tile'></div>")
        tile = transition_node(&page, "tile")
        if browser_reflow_page_at(&page, &spare, BrowserViewport(70, 180), 20) != 0: panic("zero-duration recascade")
        if transition_frame(surface, &page, 69) != 70 or transition_pixel(&page, &pixels[0], tile) != 0xff0000: panic("positive delay on a zero-duration transition")
        if transition_frame(surface, &page, 70) != 0 or transition_pixel(&page, &pixels[0], tile) != 0x0000ff: panic("zero-duration transition should jump at its deadline")

        transition_load(&page, &data, "<style>body{margin:0}.tile{height:20px;background:red;animation:mask 400ms linear;transition:background-color 1s linear}.tile.locked{background:red!important}@keyframes mask{from,to{background:lime}}@media(max-width:80px){.tile{background:blue}.tile.locked{background:blue!important}}</style><div class='tile' id='tile'></div><div class='tile locked' id='locked'></div>")
        tile = transition_node(&page, "tile")
        let locked: i64 = transition_node(&page, "locked")
        if browser_relayout_at(&page, &spare, BrowserViewport(70, 180), 0 as ptr<CssTextOverrides>, 100) != 0: panic("animation and transition recascade")
        if transition_frame(surface, &page, 300) != 316 or transition_pixel(&page, &pixels[0], tile) != 0x00ff00 or transition_pixel(&page, &pixels[0], locked) != 0xcc0033: panic("same-property keyframe or important declaration priority changed")
        if transition_frame(surface, &page, 390) != 400: panic("combined animation/transition wake must choose the earliest deadline")
        if transition_frame(surface, &page, 500) != 516 or transition_pixel(&page, &pixels[0], tile) != 0x990066: panic("keyframe masked transition duration instead of only its output")

        transition_load(&page, &data, "<style>body{margin:0}div{height:20px;background:red;transition:background-color 60s linear}@media(max-width:80px){div{background:blue}}</style><div></div>")
        if transition_frame(surface, &page, 600) != 0 or pixels[202] != 0xffff0000 as u32: panic("new document retained old transitions")
        let canvas: BrowserCanvas
        defer browser_canvas_free(&canvas)
        let pane: BrowserRect = BrowserRect(0, 0, 70, 180)
        if browser_reflow_page(&page, &spare, BrowserViewport(70, 180)) != 0: panic("live reflow")
        if browser_render_document(&canvas, &page, pane, 1, 0) != 0 or page.storage.visual.animation_next == 0: panic("transition-only window did not schedule a frame")
        page.storage.visual.animation_epoch -= 61000
        if not browser_animation_due(&page): panic("transition should use the live redraw deadline")
        if browser_render_document(&canvas, &page, pane, 1, 0) != 0 or browser_animation_due(&page) or page.storage.visual.animation_next != 0: panic("transition-only window did not deactivate its timer")
        transition_from_inherited_paint(&page, &spare, &data, surface, &pixels[0])
    print("native paint-only CSS transitions ok")
    return 0
