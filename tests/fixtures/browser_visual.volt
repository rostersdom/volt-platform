use browser_window

unsafe fn visual_link_node(page: ptr<BrowserPage>, id: string) -> i64:
    let i: i64 = 1
    while i < page.node_count:
        let attr: i64 = css_find_html_attribute(page.source, &page.nodes[i], page.attributes, "id")
        if attr >= 0 and css_range_equal(page.source, page.attributes[attr].value_start, page.attributes[attr].value_length, id): return i
        i += 1
    panic("missing visual fixture node")
    return -1

unsafe fn visual_check(path: string) -> i64:
    let page: BrowserPage
    let spare: BrowserPage
    let data: ByteBuffer
    defer bytes_free(&data)
    if browser_page_allocate(&page) == (0 as ptr<BrowserPageStorage>): return 1
    defer browser_page_free(page.storage)
    if browser_page_allocate(&spare) == (0 as ptr<BrowserPageStorage>): return 1
    defer browser_page_free(spare.storage)
    page.visual = true
    let deadline: i64 = http_deadline_after(4000)
    let network: HttpTransfer = HttpTransfer(deadline, 0 as ptr<i32>, BROWSER_HTTP_RESPONSE_LIMIT, HTML_DOCUMENT_LIMIT, false, false)
    if browser_load_candidate(&page, &data, path, -1, BrowserViewport(640, 480), &network) != 0: panic("visual page load failed")
    let first: i64 = visual_link_node(&page, "first")
    let second: i64 = visual_link_node(&page, "second")
    if page.boxes[first].y != page.boxes[second].y or page.boxes[first].x >= page.boxes[second].x or page.boxes[second].height != 52: panic("wide grid placement")
    let styles: ptr<BrowserStyle> = buffer_data(&page.storage.visual.styles)
    if styles[second].background != 0x840020: panic("initial cascade")
    let target: [8193]char
    if browser_hit_test(&page, 0, page.boxes[second].x + 2, page.boxes[second].y + 2, &target[0]) <= 0 or (&target[0]) as string != "#second": panic("wide link hit")
    if browser_reflow_page(&page, &spare, BrowserViewport(440, 480)) != 0: panic("responsive reflow")
    if page.boxes[first].x != page.boxes[second].x or page.boxes[second].y - page.boxes[first].y != 60 or page.boxes[second].height != 64: panic("narrow grid placement")
    styles = buffer_data(&page.storage.visual.styles)
    if styles[second].background != 0x005580: panic("media query did not recascade")
    if browser_hit_test(&page, 0, page.boxes[second].x + 2, page.boxes[second].y + 2, &target[0]) <= 0 or (&target[0]) as string != "#second": panic("narrow link hit")
    if browser_reflow_page(&page, &spare, BrowserViewport(460, 480)) != 0: panic("same-media reflow")
    if styles != buffer_data(&page.storage.visual.styles): panic("unnecessary style replacement")
    if browser_reflow_page(&page, &spare, BrowserViewport(640, 480)) != 0: panic("wide reflow")
    if page.boxes[first].y != page.boxes[second].y or page.boxes[second].height != 52: panic("wide placement not restored")
    let viewport_fixture: string = "<style>body{margin:0}.space{background:#1a334d}</style><div id='spacer' class='space' style='width:50vw;height:25vh'></div>"
    data.len = 0
    if http_append_text(&data, viewport_fixture) < 0 or bytes_push(&data, 0 as u8) < 0: return 1
    if browser_prepare_document(&data, "viewport.html", &page, 640) != 0: panic("viewport length layout failed")
    let spacer: i64 = visual_link_node(&page, "spacer")
    if page.boxes[spacer].width != 320 or page.boxes[spacer].height != 120: panic("viewport units did not resolve")
    if browser_reflow_page(&page, &spare, BrowserViewport(640, 320)) != 0: panic("height-only reflow failed")
    if page.boxes[spacer].height != 80 or page.boxes[spacer].width != 320: panic("viewport length did not follow height")
    let height_media: string = "<style>body{margin:0}#spacer{width:20px;height:10px;animation:draw 0s forwards}@keyframes draw{to{background:red}}@media (height >= 480px), print{#spacer{height:20px}}@media not ((aspect-ratio > 1) or (width < 1px)){@keyframes draw{to{background:blue}}}</style><div id='spacer'></div>"
    data.len = 0
    if http_append_text(&data, height_media) < 0 or bytes_push(&data, 0 as u8) < 0: return 1
    if browser_prepare_document(&data, "height-media.html", &page, 640) != 0: panic("height media layout")
    let height_target: i64 = visual_link_node(&page, "spacer")
    if page.boxes[height_target].height != 20: panic("initial height query")
    styles = buffer_data(&page.storage.visual.styles)
    let wide_animation: i64 = styles[height_target].animation[WEB_ANIMATION_NAME]
    if browser_reflow_page(&page, &spare, BrowserViewport(640, 440)) != 0 or page.boxes[height_target].height != 10: panic("height-only recascade")
    if browser_reflow_page(&page, &spare, BrowserViewport(640, 639)) != 0 or page.boxes[height_target].height != 20: panic("height query restored")
    styles = buffer_data(&page.storage.visual.styles)
    if styles[height_target].animation[WEB_ANIMATION_NAME] != wide_animation: panic("landscape keyframe binding changed")
    if browser_reflow_page(&page, &spare, BrowserViewport(640, 640)) != 0 or page.boxes[height_target].height != 20: panic("square viewport recascade")
    styles = buffer_data(&page.storage.visual.styles)
    if styles[height_target].animation[WEB_ANIMATION_NAME] == wide_animation: panic("orientation did not recascade conditional keyframes")
    let math: string = "<style>body{margin:0;--cut:10px}.space{background:#1a334d}</style><a href='#spacer' id='spacer' class='space' style='display:block;width:max(160px,calc(50% - var(--cut)));height:clamp(30px,calc(25vh - var(--cut)),160px)'></a>"
    data.len = 0
    if http_append_text(&data, math) < 0 or bytes_push(&data, 0 as u8) < 0: return 1
    if browser_prepare_document(&data, "math.html", &page, 640) != 0: panic("math length layout failed")
    let sized: i64 = visual_link_node(&page, "spacer")
    if page.boxes[sized].width != 310 or page.boxes[sized].height != 110: panic("math lengths did not resolve")
    if browser_reflow_page(&page, &spare, BrowserViewport(640, 320)) != 0: panic("math height-only reflow failed")
    if page.boxes[sized].width != 310 or page.boxes[sized].height != 70: panic("math length did not follow height")
    if browser_reflow_page(&page, &spare, BrowserViewport(440, 320)) != 0: panic("math width reflow failed")
    if page.boxes[sized].width != 210 or page.boxes[sized].height != 70: panic("math length did not follow width")
    if browser_hit_test(&page, 0, 209, 69, &target[0]) <= 0 or (&target[0]) as string != "#spacer": panic("math geometry link hit")
    if browser_hit_test(&page, 0, 210, 69, &target[0]) > 0: panic("math geometry clickable beyond its edge")
    let flex: string = "<style>body{margin:0}nav{display:flex;flex-flow:row-reverse;gap:10px}nav a{width:60px;height:24px;line-height:24px}@media(max-width:480px){nav{flex-direction:column-reverse;height:90px;align-items:flex-end}}</style><nav><a id='first' href='#first'>First</a> <a id='second' href='#second'>Second</a></nav>"
    data.len = 0
    if http_append_text(&data, flex) < 0 or bytes_push(&data, 0 as u8) < 0: return 1
    if browser_prepare_document(&data, "flex.html", &page, 640) != 0: panic("flex layout failed")
    if browser_hit_test(&page, 0, 582, 10, &target[0]) <= 0 or (&target[0]) as string != "#first": panic("reversed row link hit")
    if browser_reflow_page(&page, &spare, BrowserViewport(440, 480)) != 0: panic("flex responsive reflow")
    if browser_hit_test(&page, 0, 382, 70, &target[0]) <= 0 or (&target[0]) as string != "#first": panic("reversed column link hit")
    if browser_hit_test(&page, 0, 382, 40, &target[0]) <= 0 or (&target[0]) as string != "#second": panic("second column link hit")
    if browser_hit_test(&page, 0, 382, 60, &target[0]) > 0: panic("flex gap is not clickable")
    let position: BrowserReadingPosition = browser_reading_position(&page, 18)
    let visible: i64 = visual_link_node(&page, "second")
    if position.node != page.nodes[visible].first_child: panic("reading position skipped the first visible flex item")
    let fixed_reading: string = "<style>body{margin:0}header{height:200px}a{display:block;height:20px}footer{height:400px}@media(max-width:480px){a{position:fixed;top:0;left:0}}</style><header></header><a href='#anchor'>Anchor</a><footer>Footer</footer>"
    data.len = 0
    if http_append_text(&data, fixed_reading) < 0 or bytes_push(&data, 0 as u8) < 0: return 1
    if browser_prepare_document(&data, "reading.html", &page, 640) != 0: panic("fixed reading layout")
    position = browser_reading_position(&page, 204)
    if position.node < 1 or position.inset != 4: panic("initial reading position")
    if browser_reflow_page(&page, &spare, BrowserViewport(440, 480)) != 0: panic("fixed reading reflow")
    if browser_reading_offset(&page, position, 204) != 204: panic("a newly fixed word moved the reading position")
    if browser_reading_position(&page, 0).node == position.node: panic("a fixed word became a reading anchor")
    let overflow: string = "<style>body{margin:0}nav{display:flex;flex-flow:column-reverse;height:30px;width:60px}nav div{flex:none;height:20px;line-height:20px}</style><nav><div></div><div><a href='#overflow'>Link</a></div><div></div></nav>"
    data.len = 0
    if http_append_text(&data, overflow) < 0 or bytes_push(&data, 0 as u8) < 0: return 1
    if browser_prepare_document(&data, "overflow.html", &page, 640) != 0: panic("overflowing flex layout failed")
    if browser_hit_test(&page, 0, 2, 4, &target[0]) <= 0 or (&target[0]) as string != "#overflow": panic("partially visible link hit")
    let overlap: string = "<style>body{margin:0}nav{display:flex;flex-wrap:wrap;width:100px}nav a,nav div{width:100px;height:20px;background:blue}.short{height:8px;line-height:24px}</style><nav><a class='short' href='#first'>First link</a><a href='#second'></a></nav><nav><a class='short' href='#hidden'>Hidden link</a><div id='cover'></div></nav>"
    data.len = 0
    if http_append_text(&data, overlap) < 0 or bytes_push(&data, 0 as u8) < 0: return 1
    if browser_prepare_document(&data, "overlap.html", &page, 640) != 0: panic("overlapping links layout failed")
    if browser_hit_test(&page, 0, 20, 2, &target[0]) <= 0 or (&target[0]) as string != "#first": panic("top of first link unclickable")
    if browser_hit_test(&page, 0, 20, 10, &target[0]) <= 0 or (&target[0]) as string != "#second": panic("click reached the covered link instead of the visible one")
    let cover: i64 = visual_link_node(&page, "cover")
    if browser_hit_test(&page, 0, 20, page.boxes[cover].y + 2, &target[0]) > 0: panic("click reached a link behind a non-link box")
    let generated: string = "<style>body{margin:0;font:20px/20px monospace}a::before{content:'A'}span::after{content:'C'}a::after{content:attr(data-tail);--ink:blue;color:var(--ink)}@media(max-width:480px){a::before{content:none}a::after{content:'E';color:red}}</style><a id='link' href='#link' data-tail='D'><span>B</span></a>"
    data.len = 0
    if http_append_text(&data, generated) < 0 or bytes_push(&data, 0 as u8) < 0: return 1
    if browser_prepare_document(&data, "generated.html", &page, 640) != 0: panic("generated content layout failed")
    let owner: i64 = visual_link_node(&page, "link")
    let child: i64 = page.nodes[owner].first_child
    if child < 0 or not html_name_equal(page.source, &page.nodes[child], "span"): panic("generated content entered DOM")
    let text: i64 = page.nodes[child].first_child
    if page.text_length != 4 or page.fragment_count != 4 or not css_bytes_equal(page.flow_text, "ABCD" as ptr<char>, 4, false): panic("generated flow order")
    if text < 0 or page.nodes[owner].last_child != child or page.nodes[child].next_sibling >= 0 or page.nodes[text].kind != HTML_TEXT_NODE: panic("generated content entered DOM")
    if page.fragments[2].node_index != child or page.fragments[3].node_index != owner or css_fragment_paint_node(&page.fragments[3]) != text: panic("generated paint order")
    for i in 0..page.fragment_count:
        let run: ptr<CssFlowFragment> = &page.fragments[i]
        if browser_find_hit(&page, 0, run.x + 1, run.y + 1, 480, 0 as ptr<char>) != run.node_index: panic("generated hit origin")
        if browser_hit_test(&page, 0, run.x + 1, run.y + 1, &target[0]) <= 0 or (&target[0]) as string != "#link": panic("generated link hit")
    let overrides: ptr<CssTextOverrides> = mmap(sizeof(CssTextOverrides)) as ptr<CssTextOverrides>
    if (overrides as i64) <= 0: return 1
    defer munmap(overrides as ptr<char>, sizeof(CssTextOverrides))
    overrides.count = 1
    overrides.total = 1
    overrides.entries[0].node = owner
    overrides.entries[0].length = 1
    overrides.entries[0].text[0] = 'J'
    if browser_relayout(&page, &spare, BrowserViewport(440, 480), overrides) != 0: panic("generated media and text relayout")
    if page.text_length != 2 or not css_bytes_equal(page.flow_text, "JE" as ptr<char>, 2, false) or page.fragment_count != 2: panic("generated content should bracket overridden text")
    if page.fragments[1].color_rgb != 0xff0000 or page.fragments[1].node_index != owner or not page.boxes[child].hidden: panic("generated media style or override visibility")
    let last: ptr<CssFlowFragment> = &page.fragments[1]
    if browser_hit_test(&page, 0, last.x + 1, last.y + 1, &target[0]) <= 0 or (&target[0]) as string != "#link": panic("reflowed generated link hit")
    let covered_link: string = "<style>body{margin:0}div{position:relative;left:calc(6px + 4px)}a{display:block;position:absolute;top:0;width:100px;height:20px;font:20px/20px monospace}a::after{content:' inner'}div::after{content:'';display:block;width:100px;height:20px;background:red}</style><div id='mask'><a href='#under'>Covered link</a></div>"
    data.len = 0
    if http_append_text(&data, covered_link) < 0 or bytes_push(&data, 0 as u8) < 0: return 1
    if browser_prepare_document(&data, "covered.html", &page, 640) != 0: panic("generated positional overlap layout failed")
    let mask: i64 = visual_link_node(&page, "mask")
    if browser_find_hit(&page, 0, 15, 10, 480, 0 as ptr<char>) != mask or browser_hit_test(&page, 0, 15, 10, &target[0]) > 0: panic("generated block should cover deferred descendants")
    let covered_video: string = "<style>body{margin:0}div{height:4px}section::before{content:'';display:block;width:100px;height:20px;background:red}</style><div><video id='film' width='100' height='20'></video></div><section></section>"
    data.len = 0
    if http_append_text(&data, covered_video) < 0 or bytes_push(&data, 0 as u8) < 0: return 1
    if browser_prepare_document(&data, "covered-video.html", &page, 640) != 0: panic("generated video overlap layout failed")
    let film: i64 = visual_link_node(&page, "film")
    if browser_video_hit(&page, 5, 2) != film or browser_video_hit(&page, 5, 10) >= 0: panic("generated block should cover the video hit")
    let invisible: string = "<style>body{margin:0}.tile{position:absolute;top:0;left:0;display:block;width:60px;height:20px}.cover{visibility:hidden}.cover::before{content:'';display:block;width:20px;height:20px;visibility:visible}.hidden-text{visibility:hidden}</style><a class='tile' href='#below'></a><a class='tile cover' href='#above'></a><div class='hidden-text'>Invisible word</div><div id='reading'>Visible word</div>"
    data.len = 0
    if http_append_text(&data, invisible) < 0 or bytes_push(&data, 0 as u8) < 0: return 1
    if browser_prepare_document(&data, "invisible.html", &page, 640) != 0: panic("visibility layout failed")
    if browser_hit_test(&page, 0, 30, 5, &target[0]) <= 0 or (&target[0]) as string != "#below": panic("invisible link intercepted a hit")
    if browser_hit_test(&page, 0, 5, 5, &target[0]) <= 0 or (&target[0]) as string != "#above": panic("visible pseudo-element could not be hit")
    let reading: i64 = visual_link_node(&page, "reading")
    if page.boxes[reading].y <= 0 or browser_reading_position(&page, 0).node != page.nodes[reading].first_child: panic("invisible text affected reading anchors rather than only layout")
    let clipped: string = "<style>body{margin:0}a{position:absolute;top:0;left:0;width:100px;height:100px}.mask{clip:rect(0,60px,60px,0);transform:translateX(10px)}.child{transform:translateX(20px)}.far{position:absolute;top:600px;left:0;width:10px;height:10px;clip:rect(0 0 0 0)}</style><a href='#below'></a><div class='mask' style='position:absolute;width:100px;height:100px;top:0;left:0'><a class='child' href='#inside'></a></div><div class='far'></div>"
    data.len = 0
    if http_append_text(&data, clipped) < 0 or bytes_push(&data, 0 as u8) < 0: return 1
    if browser_prepare_document(&data, "clipped.html", &page, 640) != 0: panic("clip layout failed")
    if browser_hit_test(&page, 0, 69, 5, &target[0]) <= 0 or (&target[0]) as string != "#inside": panic("clipped point lost the visible descendant")
    if browser_hit_test(&page, 0, 70, 5, &target[0]) <= 0 or (&target[0]) as string != "#below": panic("clipped ancestor leaked a hit")
    if page.document_height != 100: panic("clipped box extended scrollable overflow")
    let disjoint: string = "<style>body{margin:0}.parent,.child{position:absolute;left:0;width:100px;height:20px}.parent{top:0;clip:rect(0,50px,900px,0)}.child{top:850px;clip:rect(0,80px,20px,60px)}</style><div class='parent'><div class='child'></div></div>"
    data.len = 0
    if http_append_text(&data, disjoint) < 0 or bytes_push(&data, 0 as u8) < 0: return 1
    if browser_prepare_document(&data, "disjoint.html", &page, 640) != 0: panic("disjoint clips layout failed")
    if page.document_height != 20: panic("disjoint clip chain added scrollable overflow")
    let equal_edges: string = "<style>body{margin:0}a{position:absolute;top:0;left:0;width:20px;height:20px;clip:rect(0,calc(4.5px),20px,4.7625q);transform:scaleX(10);transform-origin:0 0}</style><a href='#bad'></a>"
    data.len = 0
    if http_append_text(&data, equal_edges) < 0 or bytes_push(&data, 0 as u8) < 0: return 1
    if browser_prepare_document(&data, "equal-edges.html", &page, 640) != 0: panic("equal clip edges layout failed")
    if browser_hit_test(&page, 0, 44, 5, &target[0]) > 0: panic("an empty clip rectangle was clickable")
    let cropped: string = "<style>body{margin:0}div{width:30px;height:20px;overflow:hidden;transform:translateX(10px);padding:2px;border:2px solid red}a{display:block;width:80px;height:900px}@media(max-width:480px){div{overflow:visible}}</style><div><a href='#cropped'></a></div>"
    data.len = 0
    if http_append_text(&data, cropped) < 0 or bytes_push(&data, 0 as u8) < 0: return 1
    if browser_prepare_document(&data, "overflow-cropped.html", &page, 640) != 0: panic("overflow clip layout failed")
    if browser_hit_test(&page, 0, 45, 25, &target[0]) <= 0 or (&target[0]) as string != "#cropped": panic("visible overflow child was not clickable")
    if browser_hit_test(&page, 0, 46, 25, &target[0]) > 0: panic("clipped overflow child was still clickable")
    if page.document_height != 28: panic("clipped overflow extended page height")
    if browser_reflow_page(&page, &spare, BrowserViewport(440, 480)) != 0: panic("overflow clip recascade failed")
    if browser_hit_test(&page, 0, 46, 25, &target[0]) <= 0 or (&target[0]) as string != "#cropped": panic("hit used an obsolete overflow clip")
    if page.document_height != 904: panic("visible overflow did not extend page height")
    let long_link: string = "<style>body{margin:0}section{width:20px;height:30px;font:20px/30px monospace;white-space:nowrap}.vertical{overflow-y:clip}.horizontal{overflow-x:clip;padding-right:50px}</style><section class='vertical'><a href='#vertical'>MMMMMMMMMMMM</a></section><section class='horizontal'><a href='#horizontal'>MMMMMMMMMMMM</a></section>"
    data.len = 0
    if http_append_text(&data, long_link) < 0 or bytes_push(&data, 0 as u8) < 0: return 1
    if browser_prepare_document(&data, "long-line.html", &page, 640) != 0: panic("long line layout failed")
    if browser_hit_test(&page, 0, 30, 10, &target[0]) <= 0 or (&target[0]) as string != "#vertical": panic("visible line overflow was not clickable")
    if browser_hit_test(&page, 0, 69, 40, &target[0]) <= 0 or (&target[0]) as string != "#horizontal": panic("text in the padding box was not clickable")
    if browser_hit_test(&page, 0, 70, 40, &target[0]) > 0: panic("clipped text outside the padding box was clickable")
    let clip_margin: string = "<style>body{margin:0}main{position:absolute;top:450px;left:30px;width:40px;height:30px;padding:5px;border:2px solid red;contain:paint;overflow-clip-margin:border-box 6px;transform:translateX(10px)}a{position:absolute;left:-10px;top:-10px;width:120px;height:600px}</style><main><a href='#outset'></a></main>"
    data.len = 0
    if http_append_text(&data, clip_margin) < 0 or bytes_push(&data, 0 as u8) < 0: return 1
    if browser_prepare_document(&data, "overflow-clip-margin.html", &page, 640) != 0: panic("clip margin layout failed")
    if page.document_height != 500: panic("clip margin did not bound scroll overflow")
    if browser_hit_test(&page, 50, 34, 410, &target[0]) <= 0 or (&target[0]) as string != "#outset": panic("paint containment did not honor its clip outset")
    if browser_hit_test(&page, 50, 33, 410, &target[0]) > 0: panic("paint containment leaked a hit outside its clip outset")
    let rounded: string = "<style>body{margin:0}div{width:40px;height:40px;overflow:clip;border-radius:20px;transform:translateX(10px)}a{display:block;width:40px;height:60px}</style><div><a href='#curve'></a></div>"
    data.len = 0
    if http_append_text(&data, rounded) < 0 or bytes_push(&data, 0 as u8) < 0: return 1
    if browser_prepare_document(&data, "rounded-overflow.html", &page, 640) != 0: panic("rounded overflow layout failed")
    if browser_hit_test(&page, 0, 11, 1, &target[0]) > 0: panic("rounded clip leaked a corner hit")
    if browser_hit_test(&page, 0, 30, 1, &target[0]) <= 0 or (&target[0]) as string != "#curve": panic("rounded clip lost its center hit")
    let contained: string = "<style>body{margin:0}header,footer{height:520px}main{margin-left:40px;width:30px;height:30px;contain:paint}a{position:fixed;top:10px;left:10px;width:50px;height:900px}</style><header></header><main><a href='#contained'></a></main><footer></footer>"
    data.len = 0
    if http_append_text(&data, contained) < 0 or bytes_push(&data, 0 as u8) < 0: return 1
    if browser_prepare_document(&data, "paint-contained.html", &page, 640) != 0: panic("paint containment layout failed")
    if page.document_height != 1070: panic("paint containment did not bound scroll extent")
    if browser_hit_test(&page, 500, 55, 33, &target[0]) <= 0 or (&target[0]) as string != "#contained": panic("contained fixed link did not scroll with its box")
    if browser_hit_test(&page, 500, 55, 50, &target[0]) > 0: panic("contained fixed link leaked a hit")
    let contents: string = "<style>body{margin:0}main{position:relative;margin-left:40px;width:80px;height:80px}a{display:contents;position:absolute;left:250px;transform:translateX(120px);contain:paint;clip:rect(0,0,0,0)}span{position:absolute;top:10px;left:10px;width:30px;height:20px}</style><main><a href='#boxless'><span></span></a></main>"
    data.len = 0
    if http_append_text(&data, contents) < 0 or bytes_push(&data, 0 as u8) < 0: return 1
    if browser_prepare_document(&data, "boxless-link.html", &page, 640) != 0: panic("boxless link layout failed")
    if browser_hit_test(&page, 0, 55, 15, &target[0]) <= 0 or (&target[0]) as string != "#boxless": panic("boxless ancestor lost its link target")
    if browser_hit_test(&page, 0, 85, 15, &target[0]) > 0 or page.document_height != 80: panic("boxless link created extra hit or scroll geometry")
    let transparent: string = "<style>body{margin:0}a{position:absolute;top:0;left:0;width:50px;height:20px}a:last-child{opacity:0}</style><main><a href='#visible'></a><a href='#transparent'></a></main>"
    data.len = 0
    if http_append_text(&data, transparent) < 0 or bytes_push(&data, 0 as u8) < 0: return 1
    if browser_prepare_document(&data, "transparent-link.html", &page, 640) != 0: panic("opacity layout failed")
    if browser_hit_test(&page, 0, 10, 10, &target[0]) <= 0 or (&target[0]) as string != "#transparent": panic("opacity zero incorrectly disabled pointer hits")
    let layered: string = "<style>body{margin:0}a{display:block;width:40px;height:40px}#front{opacity:.5;background:red}#back{margin-top:-40px;background:blue}</style><a id='front' href='#front'></a><a id='back' href='#back'></a>"
    data.len = 0
    if http_append_text(&data, layered) < 0 or bytes_push(&data, 0 as u8) < 0: return 1
    if browser_prepare_document(&data, "layered-opacity.html", &page, 640) != 0: panic("layered opacity layout failed")
    if browser_hit_test(&page, 0, 10, 10, &target[0]) <= 0 or (&target[0]) as string != "#front": panic("opacity group hit order disagreed with the zero-level stacking phase")
    return 0

fn main() -> i64:
    match arg_at(1):
        Ok(path):
            unsafe: return visual_check(path)
        Err(error): return 1
    return 1
