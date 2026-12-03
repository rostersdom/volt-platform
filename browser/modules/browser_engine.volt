# Shared interaction helpers for the VOLT-owned browser.
use bytes
use html
use css
use utf8
use buffer
use browser_js
use browser_layout

const BROWSER_ENGINE_VIEW_WIDTH: i64 = 640
const BROWSER_ENGINE_VIEW_HEIGHT: i64 = 480
const BROWSER_TOOLBAR_HEIGHT: i64 = 56
const BROWSER_VIEW_HEIGHT: i64 = BROWSER_ENGINE_VIEW_HEIGHT - BROWSER_TOOLBAR_HEIGHT
const BROWSER_ADDRESS_LIMIT: i64 = 8192
const BROWSER_HISTORY_LIMIT: i64 = 32
const BROWSER_CANVAS_COLOR: i64 = 0xffffff

struct BrowserViewport:
    width: i64
    height: i64

struct BrowserPage:
    source: string
    source_buffer: ptr<ByteBuffer>
    nodes: ptr<HtmlNode>
    attributes: ptr<HtmlAttribute>
    node_count: i64
    styles: ptr<CssResolvedStyle>
    boxes: ptr<CssLayoutBox>
    fragments: ptr<CssFlowFragment>
    fragment_count: i64
    flow_text: ptr<char>
    text_length: i64
    document_height: i64
    layout_width: i64
    layout_height: i64
    storage: ptr<BrowserPageStorage>
    url: string
    resource_length: i64
    address: [8193]char
    scripts_enabled: bool
    visual: bool

struct BrowserPageStorage:
    nodes: Buffer<HtmlNode>
    attributes: Buffer<HtmlAttribute>
    styles: Buffer<CssResolvedStyle>
    boxes: Buffer<CssLayoutBox>
    fragments: Buffer<CssFlowFragment>
    text: Buffer<char>
    paint_order: Buffer<i32>
    js: BrowserJs
    visual: BrowserVisual
    youtube_node: i64
    youtube_media: [8193]char

unsafe fn browser_page_allocate(page: ptr<BrowserPage>) -> ptr<BrowserPageStorage>:
    let storage: ptr<BrowserPageStorage> = mmap(sizeof(BrowserPageStorage)) as ptr<BrowserPageStorage>
    if (storage as i64) <= 0: return 0 as ptr<BrowserPageStorage>
    page.storage = storage
    return storage

unsafe fn browser_page_free(storage: ptr<BrowserPageStorage>):
    if storage == (0 as ptr<BrowserPageStorage>): return
    browser_js_close(&storage.js)
    browser_visual_free(&storage.visual)
    buffer_free(&storage.paint_order)
    buffer_free(&storage.text)
    buffer_free(&storage.fragments)
    buffer_free(&storage.boxes)
    buffer_free(&storage.styles)
    buffer_free(&storage.attributes)
    buffer_free(&storage.nodes)
    munmap(storage as ptr<char>, sizeof(BrowserPageStorage))

unsafe fn browser_copy_address(destination: ptr<char>, address: string) -> i64:
    let length: i64 = __volt_strlen(address)
    if length > BROWSER_ADDRESS_LIMIT: return -90
    let source: ptr<char> = address as ptr<char>
    let i: i64 = 0
    while i < length:
        destination[i] = source[i]
        i += 1
    destination[length] = 0 as char
    return length

unsafe fn browser_fragment_start(address: string) -> i64:
    let p: ptr<char> = address as ptr<char>
    let end: i64 = 0
    while p[end] != 0 and p[end] != '#': end += 1
    return end

unsafe fn browser_find_anchor(page: ptr<BrowserPage>, name: string) -> i64:
    let decoded: [8193]char
    let source: ptr<char> = page.source as ptr<char>
    let source_length: i64 = __volt_strlen(page.source)
    let positions: ptr<WebScrollPosition> = browser_scroll_positions(page)
    let i: i64 = 1
    while i < page.node_count:
        let node: ptr<HtmlNode> = &page.nodes[i]
        if node.kind == HTML_ELEMENT and not page.boxes[i].hidden:
            let index: i64 = css_find_html_attribute(page.source, node, page.attributes, "id")
            if index < 0 and html_name_equal(page.source, node, "a"):
                index = css_find_html_attribute(page.source, node, page.attributes, "name")
            if index >= 0:
                let attr: ptr<HtmlAttribute> = &page.attributes[index]
                if attr.has_value and html_decode_attribute_range(source, source_length, attr, &decoded[0], 8193) > 0:
                    if (&decoded[0]) as string == name:
                        # Scrolling cannot bring a viewport-fixed target into view.
                        if positions != (0 as ptr<WebScrollPosition>) and positions[i].fixed_root > 0: return -1
                        return page.boxes[i].y
        i += 1
    if name == "top": return 0
    return -1

struct BrowserHistory:
    addresses: [32][8193]char
    resource_lengths: [32]i64
    first: i64
    count: i64
    current: i64

unsafe fn browser_history_init(history: ptr<BrowserHistory>):
    history.first = 0
    history.count = 0
    history.current = -1

unsafe fn browser_history_at(history: ptr<BrowserHistory>, index: i64) -> string:
    if index < 0 or index >= history.count: return ""
    let slot: i64 = (history.first + index) % BROWSER_HISTORY_LIMIT
    return (&history.addresses[slot][0]) as string

unsafe fn browser_history_resource_length(history: ptr<BrowserHistory>, index: i64) -> i64:
    if index < 0 or index >= history.count: return -1
    return history.resource_lengths[(history.first + index) % BROWSER_HISTORY_LIMIT]

unsafe fn browser_history_store(history: ptr<BrowserHistory>, index: i64, address: string, resource_length: i64):
    if index < 0:
        if browser_history_at(history, history.current) == address and browser_history_resource_length(history, history.current) == resource_length: return
        if history.current == BROWSER_HISTORY_LIMIT - 1:
            history.first = (history.first + 1) % BROWSER_HISTORY_LIMIT
        else:
            history.current += 1
        history.count = history.current + 1
    else:
        history.current = index
    let slot: i64 = (history.first + history.current) % BROWSER_HISTORY_LIMIT
    browser_copy_address(&history.addresses[slot][0], address)
    history.resource_lengths[slot] = resource_length

unsafe fn browser_anchor_for_node(source: string, nodes: ptr<HtmlNode>, attributes: ptr<HtmlAttribute>, node_count: i64, node_index: i64, url_out: ptr<char>) -> i64:
    if source == "" or nodes == (0 as ptr<HtmlNode>) or attributes == (0 as ptr<HtmlAttribute>) or node_count < 1 or node_count > HTML_NODE_LIMIT or node_index < 0 or node_index >= node_count: return -22
    let current: i64 = node_index
    let steps: i64 = 0
    while current > 0 and steps < 128:
        let parent: i64 = nodes[current].parent
        if parent < 0 or parent >= current or parent >= node_count: return -22
        if nodes[current].kind == HTML_ELEMENT and html_name_equal(source, &nodes[current], "a"):
            let start: i64 = nodes[current].attribute_start
            let count: i64 = nodes[current].attribute_count
            if start < 0 or count < 0 or start > HTML_ATTRIBUTE_LIMIT or count > HTML_ATTRIBUTE_LIMIT - start: return -22
            let a: i64 = start
            while a < start + count:
                if attributes[a].owner != current: return -22
                if html_attribute_name_equal(source, &attributes[a], "href"):
                    return html_decode_attribute(source, &attributes[a], url_out, BROWSER_ADDRESS_LIMIT + 1)
                a += 1
            return -22
        current = parent
        steps += 1
    return -22

# Writes a decoded href to a caller-owned buffer of BROWSER_ADDRESS_LIMIT + 1 bytes.
unsafe fn browser_hit_test(page: ptr<BrowserPage>, scroll_y: i64, x: i64, y: i64, url_out: ptr<char>) -> i64:
    return browser_hit_test_view(page, scroll_y, x, y, BROWSER_ENGINE_VIEW_HEIGHT, url_out)

unsafe fn browser_hit_test_view(page: ptr<BrowserPage>, scroll_y: i64, x: i64, y: i64, height: i64, url_out: ptr<char>) -> i64:
    if url_out == (0 as ptr<char>): return -22
    return browser_find_hit(page, scroll_y, x, y, height, url_out)

fn browser_hit_axis(point: i64, start: i64, size: i64) -> bool:
    if size <= 0 or point < start: return false
    if start < 0: return point < start + size
    return point - start < size

unsafe fn browser_scroll_positions(page: ptr<BrowserPage>) -> ptr<WebScrollPosition>:
    if page.visual and page.storage != (0 as ptr<BrowserPageStorage>) and buffer_len(&page.storage.visual.scroll_positions) == page.node_count:
        return buffer_data(&page.storage.visual.scroll_positions)
    return 0 as ptr<WebScrollPosition>

# Keep document geometry intact while sharing the viewport origin between paint and hit testing.
unsafe fn browser_scroll_origins(page: ptr<BrowserPage>, scroll_y: i64) -> ptr<WebScrollPosition>:
    let positions: ptr<WebScrollPosition> = browser_scroll_positions(page)
    if positions == (0 as ptr<WebScrollPosition>) or (scroll_y >= 0 and page.storage.visual.scroll_position_at == scroll_y): return positions
    positions[0].origin = 0 - scroll_y
    for node in 1..page.node_count:
        let position: ptr<WebScrollPosition> = &positions[node]
        if position.fixed_root > 0:
            position.origin = 0
            continue
        position.origin = positions[position.origin_parent].origin
        if position.container < 0: continue
        let box: ptr<CssLayoutBox> = &page.boxes[node]
        let y: i64 = box.y + position.origin
        let container: i64 = positions[position.container].origin
        if position.top != WEB_INSET_AUTO and y < position.top:
            position.origin += min(position.top - y, max(0, position.max_y + container - y))
        elif position.bottom != WEB_INSET_AUTO:
            let start: i64 = 0
            if position.top != WEB_INSET_AUTO: start = position.top
            let edge: i64 = max(page.layout_height - position.bottom, start + box.height)
            position.origin -= min(max(0, y + box.height - edge), max(0, y - position.min_y - container))
    page.storage.visual.scroll_position_at = scroll_y
    return positions

unsafe fn browser_scroll_offset(positions: ptr<WebScrollPosition>, node: i64, scroll_y: i64) -> i64:
    if positions == (0 as ptr<WebScrollPosition>): return 0 - scroll_y
    return positions[node].origin

unsafe fn browser_project_box(page: ptr<BrowserPage>, node: i64, positions: ptr<WebScrollPosition>, scroll_y: i64) -> BrowserRect:
    let box: ptr<CssLayoutBox> = &page.boxes[node]
    return BrowserRect(box.x, box.y + browser_scroll_offset(positions, node, scroll_y), box.width, box.height)

unsafe fn browser_project_run(fragment: ptr<CssFlowFragment>, positions: ptr<WebScrollPosition>, scroll_y: i64) -> CssFlowFragment:
    let run: CssFlowFragment = fragment[0]
    let offset: i64 = browser_scroll_offset(positions, run.node_index, scroll_y)
    run.y += offset
    run.clip_y += offset
    return run

unsafe fn browser_project_transforms(page: ptr<BrowserPage>, positions: ptr<WebScrollPosition>, scroll_y: i64, out: ptr<ptr<WebTransform>>) -> i64:
    out[0] = 0 as ptr<WebTransform>
    let visual: ptr<BrowserVisual> = &page.storage.visual
    if not visual.transformed_layout: return 0
    if visual.transform_scroll == scroll_y and buffer_len(&visual.view_transforms) == page.node_count:
        out[0] = buffer_data(&visual.view_transforms)
        return 0
    visual.view_transforms.storage.len = 0
    if buffer_reserve(&visual.view_transforms, page.node_count) < 0: return -12
    let styles: ptr<BrowserStyle> = buffer_data(&visual.styles)
    let transforms: ptr<WebTransform> = buffer_data(&visual.view_transforms)
    let math: WebMathView = WebMathView(buffer_data(&visual.math), buffer_len(&visual.math), page.layout_width, page.layout_height)
    transforms[0] = WebTransform(web_matrix_identity(), 0)
    for node in 1..page.node_count:
        let parent: i64 = page.nodes[node].parent
        if parent < 0 or parent >= node: return -22
        let inherited: WebTransform = transforms[parent]
        transforms[node] = inherited
        if inherited.owner >= 0 and web_transform_affects_box(&styles[node], &page.boxes[node]):
            transforms[node] = web_transform_compose(inherited, &styles[node].transform, browser_project_box(page, node, positions, scroll_y), &math, node)
    visual.transform_scroll = scroll_y
    visual.view_transforms.storage.len = page.node_count * sizeof(WebTransform)
    out[0] = transforms
    return 0

unsafe fn browser_transform_hit(transforms: ptr<WebTransform>, node: i64, x: i64, y: i64, point: ptr<WebPoint>) -> bool:
    point[0] = WebPoint(x as f64, y as f64)
    if transforms == (0 as ptr<WebTransform>): return true
    let transform: ptr<WebTransform> = &transforms[node]
    if transform.owner < 0: return false
    point[0] = web_transform_unproject(transform, point[0])
    return true

fn browser_visual_axis(point: f64, start: i64, size: i64) -> bool:
    let distance: f64 = point - (start as f64)
    return distance >= 0.0 and distance < (size as f64)

unsafe fn browser_visual_box_hit(rect: BrowserRect, transforms: ptr<WebTransform>, node: i64, x: i64, y: i64) -> bool:
    let point: WebPoint
    return browser_transform_hit(transforms, node, x, y, &point) and browser_visual_axis(point.x, rect.x, rect.w) and browser_visual_axis(point.y, rect.y, rect.h)

unsafe fn browser_visual_run_hit(run: ptr<CssFlowFragment>, transforms: ptr<WebTransform>, line: i64, advance: i64, x: i64, y: i64) -> bool:
    let point: WebPoint
    if not browser_transform_hit(transforms, run.node_index, x, y, &point): return false
    return browser_visual_axis(point.x, run.clip_x, run.clip_width) and browser_visual_axis(point.y, run.clip_y, run.clip_height) and browser_visual_axis(point.x, run.x, advance) and browser_visual_axis(point.y, run.y, line)

unsafe fn browser_find_hit(page: ptr<BrowserPage>, scroll_y: i64, x: i64, y: i64, height: i64, url_out: ptr<char>) -> i64:
    return browser_find_hit_with_run(page, scroll_y, x, y, height, url_out, 0 as ptr<i64>)

unsafe fn browser_page_paint_cursor(page: ptr<BrowserPage>, reverse: bool) -> WebPaintCursor:
    if page.visual:
        let order: ptr<Buffer<i32>> = &page.storage.paint_order
        return web_paint_cursor(page.fragments, page.node_count, page.fragment_count, buffer_data(order), buffer_len(order), reverse)
    return web_paint_cursor(page.fragments, 1, page.fragment_count, 0 as ptr<i32>, 0, reverse)

unsafe fn browser_style_hidden(page: ptr<BrowserPage>, node: i64, kind: i64) -> bool:
    if not page.visual: return false
    if kind != 0:
        let pseudo: ptr<WebPseudo> = web_pseudo_at(&page.storage.visual.generated, node, kind)
        return pseudo == (0 as ptr<WebPseudo>) or pseudo.style.invisible
    return buffer_data(&page.storage.visual.styles)[node].invisible

unsafe fn browser_overflow_clips(page: ptr<BrowserPage>) -> ptr<WebOverflowClip>:
    let clips: ptr<Buffer<WebOverflowClip>> = &page.storage.visual.overflow_clips
    if buffer_len(clips) != page.node_count: return 0 as ptr<WebOverflowClip>
    return buffer_data(clips)

unsafe fn browser_clip_hit(page: ptr<BrowserPage>, styles: ptr<BrowserStyle>, owner: i64, clips: ptr<WebOverflowClip>, overflow: i64, positions: ptr<WebScrollPosition>, transforms: ptr<WebTransform>, scroll_y: i64, x: i64, y: i64, math: ptr<WebMathView>) -> bool:
    while owner > 0:
        let clip: BrowserRect = web_clip_rect(&styles[owner], browser_project_box(page, owner, positions, scroll_y), math)
        if not browser_visual_box_hit(clip, transforms, owner, x, y): return false
        owner = styles[page.nodes[owner].parent].clip_owner
    while overflow > 0:
        let box: BrowserRect = browser_project_box(page, overflow, positions, scroll_y)
        let clip: BrowserRect = web_overflow_rect(&clips[overflow], box.x, box.y)
        let point: WebPoint
        if not browser_transform_hit(transforms, overflow, x, y, &point): return false
        let axes: i64 = clips[overflow].axes
        if (axes & 1) != 0 and not browser_visual_axis(point.x, clip.x, clip.w): return false
        if (axes & 2) != 0 and not browser_visual_axis(point.y, clip.y, clip.h): return false
        if clips[overflow].radius > 0:
            let radius: f64 = clips[overflow].radius as f64
            let dx: f64 = point.x - clamp(point.x, (clip.x as f64) + radius, ((clip.x + clip.w) as f64) - radius)
            let dy: f64 = point.y - clamp(point.y, (clip.y as f64) + radius, ((clip.y + clip.h) as f64) - radius)
            if dx * dx + dy * dy > radius * radius: return false
        overflow = clips[overflow].parent
    return true

unsafe fn browser_find_hit_with_run(page: ptr<BrowserPage>, scroll_y: i64, x: i64, y: i64, height: i64, url_out: ptr<char>, run_out: ptr<i64>) -> i64:
    if run_out != (0 as ptr<i64>): run_out[0] = -1
    if page == (0 as ptr<BrowserPage>) or x < 0 or y < 0 or y >= height or scroll_y < 0 or scroll_y > page.document_height: return -22
    let width: i64 = page.layout_width
    if width < 1: width = BROWSER_ENGINE_VIEW_WIDTH
    if x >= width: return -22
    if page.fragments == (0 as ptr<CssFlowFragment>) or page.flow_text == (0 as ptr<char>) or page.boxes == (0 as ptr<CssLayoutBox>): return -22
    if page.node_count < 1 or page.node_count > HTML_NODE_LIMIT: return -22
    let max_text: i64 = HTML_DOCUMENT_LIMIT
    if page.visual: max_text += WEB_GENERATED_TEXT_LIMIT
    if page.fragment_count < 0 or page.fragment_count > CSS_FRAGMENT_LIMIT or page.text_length < 0 or page.text_length > max_text: return -22
    if y > 9223372036854775807 - scroll_y: return -22
    let transforms: ptr<WebTransform> = 0 as ptr<WebTransform>
    let positions: ptr<WebScrollPosition>
    let styles: ptr<BrowserStyle>
    let clips: ptr<WebOverflowClip>
    let math: WebMathView
    if page.visual:
        if page.nodes == (0 as ptr<HtmlNode>) or page.storage == (0 as ptr<BrowserPageStorage>): return -22
        positions = browser_scroll_origins(page, scroll_y)
        let status: i64 = browser_project_transforms(page, positions, scroll_y, &transforms)
        if status < 0: return status
        let visual: ptr<BrowserVisual> = &page.storage.visual
        styles = buffer_data(&visual.styles)
        clips = browser_overflow_clips(page)
        math = WebMathView(buffer_data(&visual.math), buffer_len(&visual.math), page.layout_width, page.layout_height)
    let cursor: WebPaintCursor = browser_page_paint_cursor(page, true)
    while true:
        let entry: i64 = web_paint_next(&cursor)
        if entry == 0: break
        if entry < WEB_PAINT_GROUP_END: continue
        let node: i64 = entry
        if entry > 0:
            if page.boxes[node].hidden or page.nodes[node].kind != HTML_ELEMENT or browser_style_hidden(page, node, 0): continue
            if page.visual and styles[node].display == WEB_BOXLESS: continue
            if not browser_visual_box_hit(browser_project_box(page, node, positions, scroll_y), transforms, node, x, y): continue
        else:
            let fragment: ptr<CssFlowFragment> = &page.fragments[-1 - entry]
            node = fragment.node_index
            if node < 0 or node >= page.node_count or fragment.byte_start < 0 or fragment.byte_length < 0 or fragment.byte_start > page.text_length or fragment.byte_length > page.text_length - fragment.byte_start: return -22
            if page.boxes[node].hidden or browser_style_hidden(page, node, fragment.pseudo): continue
            let line: i64 = fragment.line_height
            if line == 0 and fragment.pseudo == 0: line = 16
            let advance: i64 = fragment.advance
            if transforms != (0 as ptr<WebTransform>):
                let run: CssFlowFragment = browser_project_run(fragment, positions, scroll_y)
                if fragment.line_height == 0: advance = utf8_count(page.flow_text + fragment.byte_start, fragment.byte_length) * 6
                if not browser_visual_run_hit(&run, transforms, line, advance, x, y): continue
            else:
                if not page.visual and (fragment.x < 0 or fragment.y < 0 or fragment.clip_x < 0 or fragment.clip_y < 0): continue
                let document_y: i64 = y - browser_scroll_offset(positions, node, scroll_y)
                if not browser_hit_axis(x, fragment.clip_x, fragment.clip_width) or not browser_hit_axis(document_y, fragment.clip_y, fragment.clip_height) or not browser_hit_axis(document_y, fragment.y, line): continue
                if fragment.line_height == 0: advance = utf8_count(page.flow_text + fragment.byte_start, fragment.byte_length) * 6
                if not browser_hit_axis(x, fragment.x, advance): continue
        if page.visual:
            let overflow: i64 = web_overflow_owner(clips, node, entry < 0)
            if (overflow > 0 or styles[node].clip_owner > 0) and not browser_clip_hit(page, styles, styles[node].clip_owner, clips, overflow, positions, transforms, scroll_y, x, y, &math): continue
        if url_out == (0 as ptr<char>):
            if run_out != (0 as ptr<i64>) and entry < 0: run_out[0] = -1 - entry
            return node
        let resolved: i64 = browser_anchor_for_node(page.source, page.nodes, page.attributes, page.node_count, node, url_out)
        if resolved > 0: return resolved
        if page.visual: return -1
    return -1
