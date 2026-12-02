use browser_controller

unsafe fn animation_load(page: ptr<BrowserPage>, data: ptr<ByteBuffer>, html: string):
    data.len = 0
    if http_append_text(data, html) < 0 or bytes_push(data, 0 as u8) < 0: panic("animation fixture data")
    if browser_prepare_document(data, "animation.html", page, 100) != 0: panic("animation fixture layout")

unsafe fn animation_node(page: ptr<BrowserPage>, id: string) -> i64:
    for i in 1..page.node_count:
        let attr: i64 = css_find_html_attribute(page.source, &page.nodes[i], page.attributes, "id")
        if attr >= 0 and css_range_equal(page.source, page.attributes[attr].value_start, page.attributes[attr].value_length, id): return i
    panic("missing animation fixture node")
    return -1

unsafe fn animation_pixel(page: ptr<BrowserPage>, pixels: ptr<u32>, node: i64) -> i64:
    let box: ptr<CssLayoutBox> = &page.boxes[node]
    return (pixels[box.y * 100 + box.x + box.width - 2] as i64) & 0xffffff

unsafe fn animation_frame(surface: ptr<char>, page: ptr<BrowserPage>, elapsed: i64) -> i64:
    let next: i64 = 0
    if browser_draw_document_at(surface, page, BrowserRect(0, 0, 100, 180), 1, elapsed, &next) != 0: panic("animation fixture paint")
    cairo_surface_flush(surface)
    return next

unsafe fn transition_layered_after_reflow(page: ptr<BrowserPage>, spare: ptr<BrowserPage>, data: ptr<ByteBuffer>, surface: ptr<char>, pixels: ptr<u32>):
    animation_load(page, data, "<style>body{margin:0}@layer base, theme;@layer theme{#tile{background:red}@media(max-width:80px){#tile{background:blue}}}@layer base{#tile{background:green}}#tile{display:block;width:30px;height:0;transition:background-color 1s linear}#tile::before{content:'';display:block;width:30px;height:20px;background:inherit}</style><a id='tile' href='#tile'></a>")
    if animation_frame(surface, page, 0) != 0 or pixels[2] != 0xffff0000 as u32: panic("transition should not start on first layout")
    if browser_reflow_page_at(page, spare, BrowserViewport(70, 180), 0) != 0: panic("transition media reflow")
    animation_frame(surface, page, 0)
    if pixels[2] != 0xffff0000 as u32: panic("layer change must preserve the initial transition paint on a generated box")
    animation_frame(surface, page, 500)
    if pixels[2] != 0xff800080 as u32 or pixels[30] != 0xffffffff as u32: panic("generated box must inherit the sampled transition without moving")
    let target: [8193]char
    if browser_hit_test(page, 0, 2, 2, &target[0]) <= 0 or (&target[0]) as string != "#tile": panic("transitioning pseudo box lost its hit target")
    if animation_frame(surface, page, 1000) != 0 or pixels[2] != 0xff0000ff as u32: panic("layer transition did not finish at the new style")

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
        animation_load(&page, &data, "<style>body{margin:0}.tile{display:block;width:80px;height:20px;background:green}.cycle{color:red;animation:Pulse 1000ms linear 2 forwards}.restore{animation:Pulse 1s linear}.delay{animation:Pulse 1s 500ms linear backwards}.locked{animation:Pulse 1s linear both;background:green!important}.fraction{animation:Pulse 1s linear 1.5 forwards}.unknown{animation:pULSE 1s linear both}@keyframes Pulse{from,to{background:yellow}}@keyframes Pulse {to{background:blue;color:blue;width:1px}50%{color:red}.invalid{background:white}from{background:red;color:red}50%{color:lime;background:yellow!important}}@keyframes pulse{from,to{background:yellow}}@keyframes invalid name{from,to{background:yellow}}.tail{background:#012345}</style><a href='#target' class='tile cycle' id='cycle'><span id='ink'>Ink</span><b id='black' style='color:black'>X</b></a><div id='restore' class='tile restore'></div><div id='delay' class='tile delay'></div><div id='locked' class='tile locked'></div><div id='fraction' class='tile fraction'></div><div id='inline' class='tile' style='--motion: Pulse 1s 0s linear both;animation:var(--motion);animation-duration:2s;animation:Pulse 3s, Pulse 2s'></div><div id='unknown' class='tile unknown'></div><div id='tail' class='tile tail'></div>")
        let anchor: i64 = animation_node(&page, "cycle")
        let ink: i64 = page.nodes[animation_node(&page, "ink")].first_child
        let black: i64 = page.nodes[animation_node(&page, "black")].first_child
        let restore: i64 = animation_node(&page, "restore")
        let delay: i64 = animation_node(&page, "delay")
        let locked: i64 = animation_node(&page, "locked")
        let fraction: i64 = animation_node(&page, "fraction")
        let inline_node: i64 = animation_node(&page, "inline")
        let unknown: i64 = animation_node(&page, "unknown")
        let tail: i64 = animation_node(&page, "tail")
        let geometry: ptr<CssLayoutBox> = page.boxes
        let runs: ptr<CssFlowFragment> = page.fragments
        let target: [8193]char
        if browser_draw_document(surface, &page, BrowserRect(0, 0, 100, 180), 1) != 0: panic("initial screenshot paint")
        cairo_surface_flush(surface)
        if animation_pixel(&page, &pixels[0], anchor) != 0xff0000 or animation_pixel(&page, &pixels[0], delay) != 0xff0000: panic("initial/backwards fill")
        if animation_frame(surface, &page, 500) != 516: panic("active redraw deadline")
        if animation_pixel(&page, &pixels[0], anchor) != 0x800080 or animation_pixel(&page, &pixels[0], delay) != 0xff0000: panic("linear interpolation and delay")
        if animation_pixel(&page, &pixels[0], locked) != 0x008000: panic("important background beats animation")
        if animation_pixel(&page, &pixels[0], inline_node) != 0xbf0040: panic("inline var shorthand and duration longhand cascade")
        if animation_pixel(&page, &pixels[0], tail) != 0x012345 or animation_pixel(&page, &pixels[0], unknown) != 0x008000: panic("keyframe name matching or parser recovery")
        let paint: ptr<WebAnimationPaint> = buffer_data(&page.storage.visual.animation_paint)
        if paint[ink].color != 0x00ff00 or paint[black].color != 0: panic("animated color inheritance")
        let green_ink: bool = false
        for i in 0..2000:
            if pixels[i] == 0xff00ff00 as u32: green_ink = true
        if not green_ink: panic("animated color did not reach the picture")
        if browser_hit_test(&page, 0, 75, 10, &target[0]) <= 0 or (&target[0]) as string != "#target": panic("animating link lost its hit target")
        animation_frame(surface, &page, 1000)
        if animation_pixel(&page, &pixels[0], anchor) != 0xff0000 or animation_pixel(&page, &pixels[0], restore) != 0x008000: panic("iteration reset or no-fill restoration")
        if animation_frame(surface, &page, 2100) != 0: panic("finished timelines still schedule frames")
        if animation_pixel(&page, &pixels[0], anchor) != 0x0000ff or animation_pixel(&page, &pixels[0], fraction) != 0x800080 or animation_pixel(&page, &pixels[0], delay) != 0x008000: panic("finite/fractional completion fill")
        if page.boxes != geometry or page.fragments != runs or page.boxes[anchor].width != 80 or browser_hit_test(&page, 0, 75, 10, &target[0]) <= 0: panic("animation changed geometry")

        page.storage.visual.animation_epoch = 42
        animation_load(&page, &data, "<style>body{margin:0}div{height:20px;background:green;animation-name:half;animation-duration:1s;animation-delay:500ms;animation-timing-function:linear;animation-fill-mode:both}@keyframes half{50%{background:red}}@media(max-width:80px){@keyframes half{50%{background:blue}}}</style><div id='half'></div>")
        if page.storage.visual.animation_epoch != 0: panic("new document did not reset the epoch")
        let half: i64 = animation_node(&page, "half")
        if animation_frame(surface, &page, 0) != 500 or pixels[2] != 0xff008000 as u32: panic("delay scheduling or implicit endpoint")
        animation_frame(surface, &page, 1000)
        if pixels[2] != 0xffff0000 as u32: panic("longhands or keyframe midpoint")
        if browser_reflow_page(&page, &spare, BrowserViewport(70, 180)) != 0: panic("keyframe-only media recascade failed")
        animation_frame(surface, &page, 1000)
        if pixels[2] != 0xff0000ff as u32 or page.boxes[half].width != 70: panic("media keyframe or geometry stale")

        let canvas: BrowserCanvas
        defer browser_canvas_free(&canvas)
        let pane: BrowserRect = BrowserRect(0, 0, 70, 180)
        if browser_render_document(&canvas, &page, pane, 1, 0) != 0: panic("window animation paint")
        if page.storage.visual.animation_epoch == 0 or page.storage.visual.animation_next != 500: panic("window did not arm the first deadline")
        page.storage.visual.animation_epoch += 10000
        if browser_animation_due(&page): panic("window redraw before deadline")
        page.storage.visual.animation_epoch -= 12000
        if not browser_animation_due(&page): panic("window missed redraw deadline")
        if browser_render_document(&canvas, &page, pane, 1, 0) != 0 or browser_animation_due(&page): panic("window did not retire completed animation")

        animation_load(&page, &data, "<style>body{margin:0}div{height:20px;animation: loop 1s -.25s linear infinite}@keyframes loop{from{background:none}to{background:red}}</style><div></div>")
        if animation_frame(surface, &page, 0) != 16 or pixels[2] != 0xffffbfbf as u32: panic("negative delay on an infinite animation")
        if animation_frame(surface, &page, 1000) != 1016 or pixels[2] != 0xffffbfbf as u32: panic("infinite animation did not repeat")
        animation_load(&page, &data, "<style>body{margin:0}div{height:20px;animation:bounded 0s forwards}@keyframes bounded{to{background:green}}@keyframes bounded{0%,1%,2%,3%,4%,5%,6%,7%,8%,9%,10%,11%,12%,13%,14%,15%,16%,17%,18%,19%,20%,21%,22%,23%,24%,25%,26%,27%,28%,29%,30%,31%{background:red}to{background:red}}.still{border:1px solid blue}</style><div class='still'></div>")
        if animation_frame(surface, &page, 0) != 0 or pixels[102] != 0xff008000 as u32 or pixels[101] != 0xff008000 as u32 or pixels[2] != 0xff0000ff as u32: panic("keyframe limit, zero-duration fill, or adjacent rule recovery")
        if abs(web_animation_ease(50000, 0) - 80240) > 10: panic("default CSS ease")
        if web_animation_mix(-1, 0xff0000, 50000) != web_pack_color(0xff0000, 128): panic("transparent color interpolates in premultiplied alpha")
        animation_load(&page, &data, "<style>body{margin:0}@layer base,theme;@layer theme{@keyframes pulse{to{background:blue}}}@layer base{@keyframes pulse{to{background:red}}div.locked{background:green!important}}div{height:calc(10px * 2);animation:pulse 0s forwards}div.locked{background:red!important}</style><div></div><div class='locked'></div>")
        if animation_frame(surface, &page, 0) != 0 or pixels[2] != 0xff0000ff as u32 or pixels[2002] != 0xff008000 as u32: panic("keyframe names and important colors must follow layer order")
        animation_load(&page, &data, "<style>body{margin:0}div{height:0;animation:theme 0s forwards}div::before{content:'';display:block;width:calc(10px * 2);height:20px;background:inherit}@layer base{@keyframes theme{to{background:red}}}@keyframes theme{to{background:#135799}}</style><div></div>")
        if animation_frame(surface, &page, 0) != 0 or pixels[1002] != 0xff135799 as u32 or pixels[1020] != 0xffffffff as u32: panic("unlayered animation and generated background inheritance")
        transition_layered_after_reflow(&page, &spare, &data, surface, &pixels[0])
    print("native paint-only CSS animations ok")
    return 0
