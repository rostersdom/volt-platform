use browser_styles
use browser_images
use browser_video
use browser_stacking

struct BrowserVisual:
    sheet: BrowserStyleSheet
    styles: Buffer<BrowserStyle>
    math: Buffer<WebMathNode>
    generated: WebGenerated
    images: BrowserImages
    has_video: bool
    media_allowed: bool
    video: BrowserVideo
    animation_epoch: i64
    animation_next: i64
    animation_paint: Buffer<WebAnimationPaint>
    transitions: Buffer<WebTransition>
    positioned_layout: bool
    scroll_positions: Buffer<WebScrollPosition>
    scroll_position_at: i64
    transformed_layout: bool
    transform_scroll: i64
    view_transforms: Buffer<WebTransform>
    overflow_clips: Buffer<WebOverflowClip>
    cssom_edges: Buffer<WebBoxEdges>
    opacity_depth: i64

struct WebAnimationPaint:
    color: i64
    background: i64

struct WebMetrics:
    layout: ptr<char>
    font: ptr<char>
    size: i64
    family: i64
    weight: i32
    italic: i32

struct WebMeasure:
    width: i64                # Pango units so fractions survive across words.
    height: i64
    baseline: i64

struct WebFlexItem:
    basis: i64
    inner: i64
    minimum: i64
    maximum: i64
    size: i64
    next: i64
    width: i64
    min_width: i64
    max_width: i64
    violation: i64
    frozen: bool

struct WebFlexMeasure:
    width: i64
    basis: i64
    height_basis: i64
    height: i64
    unclamped: bool
    valid: bool

struct WebFlexLine:
    after: i64
    count: i64
    used: i64
    cross: i64
    top: i64

struct WebFlexAxis:
    column: bool
    reverse: bool
    wrap: i64
    main: i64
    cross: i64
    gap: i64
    line_gap: i64

struct WebOffset:
    x: i64
    y: i64

struct WebPositionLayout:
    offset: WebOffset
    content_width: i64
    content_height: i64
    percentage_width: i64
    first_run: i64
    after_run: i64
    block: bool
    deferred: bool

struct WebScrollPosition:
    fixed_root: i64
    origin_parent: i64
    container: i64  # -1 for an ordinary box (no sticky constraints).
    top: i64
    bottom: i64
    min_y: i64
    max_y: i64
    origin: i64

struct WebGridOverflow:
    node: i64
    end: i64

struct WebOverflowClip:
    parent: i64
    axes: i64  # 1 for x, 2 for y.
    relative: BrowserRect
    radius: i64
    basis: i64

struct WebBoxEdges:
    horizontal: i64
    vertical: i64
    placed: bool

struct WebLayout:
    output: ptr<CssLayoutContext>
    styles: ptr<BrowserStyle>
    generated: ptr<WebGenerated>
    images: ptr<BrowserImages>
    attrs: ptr<HtmlAttribute>
    metrics: ptr<WebMetrics>
    scratch: ptr<char>
    scratch_capacity: i64
    source_length: i64
    overrides: ptr<CssTextOverrides>
    transfer: ptr<HttpTransfer>
    table_columns: i64
    flex_items: ptr<Buffer<WebFlexItem>>
    flex_lines: ptr<Buffer<WebFlexLine>>
    flex_measures: ptr<Buffer<WebFlexMeasure>>
    measure_boxes: ptr<Buffer<CssLayoutBox>>
    flex_probe: i64
    measuring: bool
    math: ptr<WebMathView>
    positions: ptr<WebPositionLayout>
    grid_overflow: ptr<Buffer<WebGridOverflow>>
    cssom_edges: ptr<WebBoxEdges>
    overflow_clips: ptr<WebOverflowClip>

struct WebMargin:
    positive: i64
    negative: i64

fn web_margin_join(strut: WebMargin, margin: i64) -> WebMargin:
    return WebMargin(max(strut.positive, max(0, margin)), min(strut.negative, min(0, margin)))

fn web_margin_delta(prior: WebMargin, margin: i64) -> i64:
    if prior.positive < 0: return margin
    let joined: WebMargin = web_margin_join(prior, margin)
    return joined.positive + joined.negative - prior.positive - prior.negative

struct WebFlow:
    x: i64
    y: i64
    width: i64
    used: i64
    first: i64
    ascent: i64
    descent: i64
    margin: WebMargin
    align: i64
    space: bool
    height_basis: i64
    collapse_top: bool
    leading: i64
    indent: i64
    indent_mode: i64
    first_line_ended: bool
    forced_line: bool

struct WebBlock:
    x: i64
    y: i64
    width: i64
    basis: i64
    fill: bool
    height: i64
    height_basis: i64
    adjoining: WebMargin  # Already included in y; negative positive-part means no adjoining margin.

struct WebRowAlignment:
    bottom: i64
    fragment: i64
    width: i64
    height: i64
    reverse: bool
    tracks: ptr<i64>

struct WebTextStyle:
    node: i64
    style: ptr<BrowserStyle>
    pseudo: i64
    paint_after: i64

unsafe fn browser_visual_free(visual: ptr<BrowserVisual>):
    browser_video_close(&visual.video)
    browser_images_free(&visual.images)
    browser_sheet_free(&visual.sheet)
    buffer_free(&visual.styles)
    buffer_free(&visual.math)
    buffer_free(&visual.animation_paint)
    buffer_free(&visual.transitions)
    buffer_free(&visual.scroll_positions)
    buffer_free(&visual.overflow_clips)
    buffer_free(&visual.cssom_edges)
    buffer_free(&visual.view_transforms)
    buffer_free(&visual.generated.slots)
    buffer_free(&visual.generated.entries)
    bytes_free(&visual.generated.text)

unsafe fn web_set_font(metrics: ptr<WebMetrics>, style: ptr<BrowserStyle>):
    if metrics.size == style.font and metrics.family == style.family and metrics.weight == style.weight and metrics.italic == style.italic: return
    # Use Noto Sans before the desktop alias, which can select a narrower UI face.
    let family: string = "Times New Roman, Liberation Serif, serif"
    if style.family == 1: family = "Arial, Liberation Sans, sans-serif"
    elif style.family == 2: family = "monospace"
    elif style.family == 3: family = "Noto Sans, sans-serif"
    pango_font_description_set_family(metrics.font, family as ptr<char>)
    pango_font_description_set_absolute_size(metrics.font, (style.font * PANGO_SCALE) as f64)
    pango_font_description_set_weight(metrics.font, style.weight)
    pango_font_description_set_style(metrics.font, style.italic)
    pango_layout_set_font_description(metrics.layout, metrics.font)
    metrics.size = style.font
    metrics.family = style.family
    metrics.weight = style.weight
    metrics.italic = style.italic

unsafe fn web_measure(metrics: ptr<WebMetrics>, style: ptr<BrowserStyle>, text: ptr<char>, length: i64) -> WebMeasure:
    web_set_font(metrics, style)
    pango_layout_set_text(metrics.layout, text, length as i32)
    let width: i32 = 0
    let natural: i32 = 0
    pango_layout_get_size(metrics.layout, &width, &natural)
    let pixels: i64 = ((natural as i64) + PANGO_SCALE - 1) / PANGO_SCALE
    let height: i64 = style.line_height
    if height >= WEB_LINE_RATIO: height = ((height - WEB_LINE_RATIO) * style.font + 50) / 100
    if height < 1: height = max(1, pixels)
    let natural_baseline: i64 = ((pango_layout_get_baseline(metrics.layout) as i64) + PANGO_SCALE / 2) / PANGO_SCALE
    let baseline: i64 = max(0, min(height, natural_baseline + (height - pixels) / 2))
    return WebMeasure(max(0, width as i64), height, baseline)

unsafe fn web_current(doc: ptr<WebLayout>) -> i64:
    if doc.transfer == (0 as ptr<HttpTransfer>): return 0
    return min(0, http_transfer_remaining(doc.transfer))

unsafe fn web_line_indent(flow: ptr<WebFlow>) -> i64:
    let indented: bool = not flow.first_line_ended or (flow.forced_line and (flow.indent_mode & WEB_INDENT_EACH) != 0)
    if (flow.indent_mode & WEB_INDENT_HANGING) != 0: indented = not indented
    if indented: return flow.indent
    return 0

unsafe fn web_set_indent(doc: ptr<WebLayout>, flow: ptr<WebFlow>, style: ptr<BrowserStyle>):
    flow.indent = web_inset_pixels(style.indent, flow.width, doc.math)
    flow.indent_mode = style.indent_mode
    flow.first_line_ended = false
    flow.forced_line = false

unsafe fn web_inline_cursor(out: ptr<CssLayoutContext>, flow: ptr<WebFlow>) -> i64:
    let indent: i64 = web_line_indent(flow)
    if flow.first == out.fragment_count: return flow.x + indent
    return flow.x + indent + (flow.used - indent * PANGO_SCALE + PANGO_SCALE / 2) / PANGO_SCALE

unsafe fn web_flush(doc: ptr<WebLayout>, flow: ptr<WebFlow>):
    let out: ptr<CssLayoutContext> = doc.output
    if flow.first < out.fragment_count:
        let pixels: i64 = web_inline_cursor(out, flow) - flow.x
        let shift: i64 = 0
        if flow.align == 1: shift = max(0, (flow.width - pixels) / 2)
        elif flow.align == 2: shift = max(0, flow.width - pixels)
        let i: i64 = flow.first
        while i < out.fragment_count:
            let run: ptr<CssFlowFragment> = &out.fragments[i]
            run.x += shift
            run.y += flow.ascent - run.baseline
            if run.byte_length == 0 and run.pseudo == 0:
                out.boxes[run.node_index] = CssLayoutBox(run.x, run.y, run.advance, run.line_height, false)
            elif out.boxes[run.node_index].height == 0 and out.nodes[run.node_index].kind == HTML_TEXT_NODE:
                out.boxes[run.node_index].y = run.y
                out.boxes[run.node_index].height = run.line_height
            i += 1
        flow.y += max(1, flow.ascent + flow.descent)
        flow.margin = WebMargin(0, 0)
        flow.first_line_ended = true
        flow.forced_line = false
    flow.first = out.fragment_count
    flow.used = 0
    flow.ascent = 0
    flow.descent = 0
    flow.space = false

unsafe fn web_fragment(doc: ptr<WebLayout>, flow: ptr<WebFlow>, item: WebTextStyle, text: ptr<char>, length: i64, measure: WebMeasure) -> i64:
    let out: ptr<CssLayoutContext> = doc.output
    if out.fragment_count >= out.fragment_capacity or length > out.text_capacity - out.text_length: return -7
    if flow.collapse_top:
        flow.collapse_top = false
        flow.margin = WebMargin(0, 0)
    let indent: i64 = web_line_indent(flow)
    if flow.first == out.fragment_count: flow.used = indent * PANGO_SCALE
    let i: i64 = 0
    while i < length:
        out.text_bytes[out.text_length + i] = text[i]
        i += 1
    let laid: i64 = flow.used - indent * PANGO_SCALE
    let start: i64 = indent + (laid + PANGO_SCALE / 2) / PANGO_SCALE
    let end: i64 = indent + (laid + measure.width + PANGO_SCALE / 2) / PANGO_SCALE
    let clip_start: i64 = min(0, indent)
    # Line width determines wrapping, not the overflow clip used for paint and hits.
    let clip_width: i64 = max(flow.width, end) - clip_start
    out.fragments[out.fragment_count] = CssFlowFragment(item.node, out.text_length, length, flow.x + start, flow.y, item.style.color, flow.x + clip_start, flow.y, clip_width, 2147483647, end - start, measure.height, measure.baseline, item.pseudo, item.paint_after, CssImageEdges(0 as i16, 0 as i16, 0 as i16, 0 as i16))
    out.text_length += length
    out.fragment_count += 1
    flow.used += measure.width
    flow.ascent = max(flow.ascent, measure.baseline)
    flow.descent = max(flow.descent, measure.height - measure.baseline)
    return 0

unsafe fn web_word(doc: ptr<WebLayout>, flow: ptr<WebFlow>, item: WebTextStyle, text: ptr<char>, length: i64) -> i64:
    let style: ptr<BrowserStyle> = item.style
    let measure: WebMeasure = web_measure(doc.metrics, style, text, length)
    let gap: WebMeasure
    if flow.space and flow.first < doc.output.fragment_count:
        gap = web_measure(doc.metrics, style, " " as ptr<char>, 1)
    if style.whitespace != 1 and style.whitespace != 2 and flow.first < doc.output.fragment_count and flow.used + gap.width + measure.width > flow.width * PANGO_SCALE:
        web_flush(doc, flow)
        gap.width = 0
    if gap.width > 0:
        let status: i64 = web_fragment(doc, flow, item, " " as ptr<char>, 1, gap)
        if status < 0: return status
    flow.space = false
    return web_fragment(doc, flow, item, text, length, measure)

unsafe fn web_text(doc: ptr<WebLayout>, flow: ptr<WebFlow>, item: WebTextStyle, text: ptr<char>, length: i64) -> i64:
    let mode: i64 = item.style.whitespace
    let preserve: bool = mode == 2 or mode == 3
    let position: i64 = 0
    let next_check: i64 = 0
    while position < length:
        if position >= next_check:
            let remaining: i64 = web_current(doc)
            if remaining < 0: return remaining
            next_check = position + 1024
        if mode >= 2 and (text[position] == '\r' or text[position] == '\n'):
            if text[position] == '\r' and position + 1 < length and text[position + 1] == '\n': position += 1
            web_line_break(doc, flow, item.style)
            position += 1
            continue
        if not preserve and css_space(text[position]):
            flow.space = true
            position += 1
            continue
        let start: i64 = position
        let gap: bool = css_space(text[position])
        # Bound shaping work per run and split at a scalar boundary.
        while position < length and position - start < 256:
            if text[position] == '\r' or text[position] == '\n': break
            if gap and not css_space(text[position]): break
            if not gap and css_space(text[position]): break
            utf8_next(text, &position, length)
        let status: i64 = web_word(doc, flow, item, text + start, position - start)
        if status < 0: return status
    return 0

unsafe fn web_node_text(doc: ptr<WebLayout>, flow: ptr<WebFlow>, node: i64, text: ptr<char>, length: i64) -> i64:
    return web_text(doc, flow, WebTextStyle(node, &doc.styles[node], 0, 0), text, length)

unsafe fn web_line_break(doc: ptr<WebLayout>, flow: ptr<WebFlow>, style: ptr<BrowserStyle>):
    let before: i64 = flow.y
    web_flush(doc, flow)
    if before == flow.y: flow.y += web_measure(doc.metrics, style, " " as ptr<char>, 1).height
    flow.margin = WebMargin(0, 0)
    flow.collapse_top = false
    flow.first_line_ended = true
    flow.forced_line = true

unsafe fn web_attr_pixels(doc: ptr<WebLayout>, node: i64, name: string) -> i64:
    let index: i64 = css_find_html_attribute(doc.output.html_source, &doc.output.nodes[node], doc.attrs, name)
    if index < 0 or not doc.attrs[index].has_value: return -1
    let p: ptr<char> = (doc.output.html_source as ptr<char>) + doc.attrs[index].value_start
    let n: i64 = doc.attrs[index].value_length
    let size: i64 = 0
    let i: i64 = 0
    while i < n:
        if p[i] < '0' or p[i] > '9': return -1
        size = size * 10 + (p[i] as i64 - 48)
        if size > 4096: return -1
        i += 1
    if n == 0: return -1
    return size

unsafe fn web_image_aspect(doc: ptr<WebLayout>, node: i64, style: ptr<BrowserStyle>) -> i64:
    if style.aspect > 0: return style.aspect
    let width: i64 = web_attr_pixels(doc, node, "width")
    let height: i64 = web_attr_pixels(doc, node, "height")
    if width > 0 and height > 0: return max(1, (width * 10000 + height / 2) / height)
    return 0

unsafe fn web_image(doc: ptr<WebLayout>, flow: ptr<WebFlow>, node: i64, block_height: i64) -> i64:
    let image: ptr<BrowserImage> = browser_image_at(doc.images, node)
    let out: ptr<CssLayoutContext> = doc.output
    let style: ptr<BrowserStyle> = &doc.styles[node]
    let inline: bool = block_height < -1
    let contain_width: bool = (style.containment & (WEB_CONTAIN_SIZE | WEB_CONTAIN_INLINE_SIZE)) != 0
    let contain_height: bool = (style.containment & WEB_CONTAIN_SIZE) != 0
    if image == (0 as ptr<BrowserImage>):
        if contain_width: return 0
        let index: i64 = css_find_html_attribute(out.html_source, &out.nodes[node], doc.attrs, "alt")
        if index < 0 or not doc.attrs[index].has_value: return 0
        let alt: ptr<HtmlAttribute> = &doc.attrs[index]
        let length: i64 = html_decode_attribute_range(out.html_source as ptr<char>, doc.source_length, alt, doc.scratch, doc.scratch_capacity)
        if length <= 0: return 0
        return web_node_text(doc, flow, node, doc.scratch, length)
    let width: i64 = web_pixels(style.width, flow.width, doc.math)
    let height: i64 = web_definite_length(style.height, flow.height_basis, doc.math)
    let edges: [4]i16
    let horizontal: i64 = 0
    let vertical: i64 = 0
    if inline:
        for side in 0..4:
            let inset: i64 = web_pixels(style.padding[side], flow.width, doc.math) + web_border_edge(style, side)
            edges[side] = inset as i16
            if side % 2 == 0: vertical += inset
            else: horizontal += inset
        if style.border_box:
            if width >= 0: width = max(0, width - horizontal)
            if height >= 0: height = max(0, height - vertical)
    if width < 0 and not style.width_set: width = web_attr_pixels(doc, node, "width")
    if height < 0 and not style.height_set: height = web_attr_pixels(doc, node, "height")
    let ratio: i64 = 0
    if contain_height: ratio = web_image_aspect(doc, node, style)
    if contain_width and width < 0:
        width = style.intrinsic_width
        if ratio > 0 and height >= 0: width = max(width, min(4096, (height * ratio + 5000) / 10000))
    if contain_height and height < 0:
        height = style.intrinsic_height
        if ratio > 0: height = max(height, min(4096, (width * 10000 + ratio / 2) / ratio))
    if width < 0 and height < 0: width = image.width
    if width < 0: width = max(1, height * image.width / image.height)
    let limit: i64 = web_pixels(style.max_width, flow.width, doc.math)
    if limit >= 0:
        if inline and style.border_box: limit = max(0, limit - horizontal)
        width = min(width, limit)
    width = min(max(0, flow.width - horizontal), width)
    if not inline:
        width = flow.width
        height = block_height
    if height < 0:
        if contain_width: height = image.height
        else: height = max(1, width * image.height / image.width)
    if inline:
        height = min(4096, height)
        let maximum: i64 = web_definite_length(style.max_height, flow.height_basis, doc.math)
        if maximum >= 0:
            if style.border_box: maximum = max(0, maximum - vertical)
            height = min(maximum, height)
        width += horizontal
        height += vertical
    if width < 0 or height <= 0 or (width == 0 and (not contain_width or not inline)): return 0
    let gap: WebMeasure
    if flow.space and flow.first < out.fragment_count:
        gap = web_measure(doc.metrics, style, " " as ptr<char>, 1)
    if flow.first < out.fragment_count and flow.used + gap.width + width * PANGO_SCALE > flow.width * PANGO_SCALE:
        web_flush(doc, flow)
        gap.width = 0
    if gap.width > 0:
        let status: i64 = web_fragment(doc, flow, WebTextStyle(node, style, 0, 0), " " as ptr<char>, 1, gap)
        if status < 0: return status
    flow.space = false
    let fragment: i64 = out.fragment_count
    let status: i64 = web_fragment(doc, flow, WebTextStyle(node, style, 0, 0), 0 as ptr<char>, 0, WebMeasure(width * PANGO_SCALE, height, height))
    if status == 0 and inline:
        out.fragments[fragment].image_edges = CssImageEdges(edges[0], edges[1], edges[2], edges[3])
    return status

unsafe fn web_margin(style: ptr<BrowserStyle>, side: i64, width: i64, math: ptr<WebMathView>) -> i64:
    let value: i64 = web_inset_pixels(style.margin[side], max(0, width), math)
    if value == WEB_MARGIN_AUTO: return 0
    return value

unsafe fn web_size_contained(doc: ptr<WebLayout>, node: i64, flags: i64) -> bool:
    let style: ptr<BrowserStyle> = &doc.styles[node]
    if style.display == WEB_TABLE or style.display == WEB_TABLE_CELL: return false
    return web_containment_applies(doc.output, doc.styles, node, flags)

unsafe fn web_definite_length(value: i64, basis: i64, math: ptr<WebMathView>) -> i64:
    if basis < 0 and web_has_percentage(value): return WEB_AUTO
    return web_pixels(value, max(0, basis), math)

unsafe fn web_defer_positioned(doc: ptr<WebLayout>, node: i64, x: i64, y: i64):
    if doc.measuring: return
    doc.output.boxes[node] = CssLayoutBox(x, y, 0, 0, false)
    doc.positions[node].deferred = true

unsafe fn web_align_row(doc: ptr<WebLayout>, first: i64, after: i64, row: WebRowAlignment):
    let out: ptr<CssLayoutContext> = doc.output
    let parent: i64 = web_box_parent(out.nodes, doc.styles, first)
    let node: i64 = first
    let at: i64 = row.fragment
    let column: i64 = 0
    while node >= 0 and node != after:
        let box: ptr<CssLayoutBox> = &out.boxes[node]
        let style: ptr<BrowserStyle> = &doc.styles[node]
        let next: i64 = web_box_next(doc, parent, node)
        let end: i64 = web_subtree_end(out, node)
        let shift: i64 = 0
        if not box.hidden and not web_out_of_flow(style.position) and (out.nodes[node].kind == HTML_ELEMENT or box.height > 0):
            let align: i64 = web_item_align(doc, node, &doc.styles[parent])
            let width: i64 = box.width
            if row.width > 0: width = row.width
            if row.tracks != (0 as ptr<i64>):
                width = row.tracks[column]
                column += 1
            let free: i64 = max(0, row.bottom - box.y - box.height - web_margin(style, 2, width, doc.math))
            let replaced: bool = web_replaced_item(out, node)
            let auto_top: bool = style.margin[0] == WEB_MARGIN_AUTO and doc.styles[parent].display == WEB_FLEX
            let auto_bottom: bool = style.margin[2] == WEB_MARGIN_AUTO and doc.styles[parent].display == WEB_FLEX
            if auto_top or auto_bottom:
                if auto_top:
                    if auto_bottom: shift += free / 2
                    else: shift += free
            elif align == WEB_ALIGN_STRETCH and style.height == WEB_AUTO and not replaced and (row.tracks == (0 as ptr<i64>) or row.height < 0):
                let limit: i64 = web_definite_length(style.max_height, row.height, doc.math)
                if limit >= 0 and not style.border_box:
                    limit += web_pixels(style.padding[0], width, doc.math) + web_pixels(style.padding[2], width, doc.math) + web_border_edge(style, 0) + web_border_edge(style, 2)
                let stretch: i64 = free
                if limit >= 0: stretch = min(stretch, max(0, limit - box.height))
                box.height += stretch
                if row.reverse: shift += free - stretch
            elif align == WEB_ALIGN_CENTER: shift += free / 2
            elif (align == WEB_ALIGN_END and not row.reverse) or (align != WEB_ALIGN_END and row.reverse): shift += free
        if shift != 0:
            let i: i64 = node
            while i < end:
                if not out.boxes[i].hidden: out.boxes[i].y += shift
                i += 1
        while at < out.fragment_count and css_fragment_paint_node(&out.fragments[at]) < end:
            out.fragments[at].y += shift
            out.fragments[at].clip_y += shift
            at += 1
        node = next

unsafe fn web_subtree_end(out: ptr<CssLayoutContext>, index: i64) -> i64:
    let node: i64 = index
    while node > 0:
        if out.nodes[node].next_sibling >= 0: return out.nodes[node].next_sibling
        node = out.nodes[node].parent
    return out.node_count

unsafe fn web_box_sibling(nodes: ptr<HtmlNode>, parent: i64, node: i64) -> i64:
    while node > parent:
        if nodes[node].next_sibling >= 0: return nodes[node].next_sibling
        node = nodes[node].parent
    return -1

unsafe fn web_box_child(doc: ptr<WebLayout>, parent: i64, node: i64) -> i64:
    let nodes: ptr<HtmlNode> = doc.output.nodes
    while node >= 0:
        if doc.styles[node].display != WEB_BOXLESS: return node
        if nodes[node].first_child >= 0:
            node = nodes[node].first_child
            continue
        node = web_box_sibling(nodes, parent, node)
    return -1

unsafe fn web_box_next(doc: ptr<WebLayout>, parent: i64, node: i64) -> i64:
    return web_box_child(doc, parent, web_box_sibling(doc.output.nodes, parent, node))

unsafe fn web_generated_block(doc: ptr<WebLayout>, flow: ptr<WebFlow>, item: WebTextStyle, text: ptr<char>, length: i64) -> i64:
    web_flush(doc, flow)
    let out: ptr<CssLayoutContext> = doc.output
    if out.fragment_count >= out.fragment_capacity: return -7
    let style: ptr<BrowserStyle> = item.style
    let basis: i64 = flow.width
    let left: i64 = web_margin(style, 3, basis, doc.math)
    let right: i64 = web_margin(style, 1, basis, doc.math)
    let top: i64 = web_margin(style, 0, basis, doc.math)
    let bottom: i64 = web_margin(style, 2, basis, doc.math)
    let pad_left: i64 = web_pixels(style.padding[3], basis, doc.math) + web_border_edge(style, 3)
    let pad_top: i64 = web_pixels(style.padding[0], basis, doc.math) + web_border_edge(style, 0)
    let horizontal: i64 = pad_left + web_pixels(style.padding[1], basis, doc.math) + web_border_edge(style, 1)
    let vertical: i64 = pad_top + web_pixels(style.padding[2], basis, doc.math) + web_border_edge(style, 2)
    let available: i64 = max(0, basis - left - right)
    let width: i64 = web_pixels(style.width, basis, doc.math)
    if width == WEB_FIT:
        width = 0
        if length > 0: width = (web_measure(doc.metrics, style, text, length).width + PANGO_SCALE - 1) / PANGO_SCALE
        width = min(available, width)
    let minimum: i64 = web_pixels(style.min_width, basis, doc.math)
    let maximum: i64 = web_pixels(style.max_width, basis, doc.math)
    if not style.border_box:
        if width >= 0: width += horizontal
        minimum += horizontal
        if maximum >= 0: maximum += horizontal
    if width < 0: width = available
    if maximum >= 0: width = min(maximum, width)
    width = max(horizontal, max(minimum, width))
    let x: i64 = flow.x + left
    if style.margin[3] == WEB_MARGIN_AUTO:
        let extra: i64 = max(0, available - width)
        if style.margin[1] == WEB_MARGIN_AUTO: x += extra / 2
        else: x += extra
    let y: i64 = flow.y + web_margin_delta(flow.margin, top)
    if flow.collapse_top:
        flow.leading = y - flow.y
        flow.collapse_top = false
    let marker: i64 = out.fragment_count
    let byte_start: i64 = out.text_length
    out.fragment_count += 1
    let inside: WebFlow = WebFlow(x + pad_left, y + pad_top, max(1, width - horizontal), 0, out.fragment_count, 0, 0, WebMargin(0, 0), style.align, false, WEB_AUTO, false, 0, 0, 0, false, false)
    web_set_indent(doc, &inside, style)
    let status: i64 = web_text(doc, &inside, item, text, length)
    if status < 0: return status
    web_flush(doc, &inside)
    let height: i64 = web_definite_length(style.height, flow.height_basis, doc.math)
    minimum = max(0, web_definite_length(style.min_height, flow.height_basis, doc.math))
    maximum = web_definite_length(style.max_height, flow.height_basis, doc.math)
    if not style.border_box:
        if height >= 0: height += vertical
        minimum += vertical
        if maximum >= 0: maximum += vertical
    if height < 0: height = inside.y - y + vertical - pad_top
    if maximum >= 0: height = min(maximum, height)
    height = max(vertical, max(minimum, height))
    out.fragments[marker] = CssFlowFragment(item.node, byte_start, 0, x, y, 0, x, y, width, height, width, height, 0, item.pseudo, item.paint_after, CssImageEdges(0 as i16, 0 as i16, 0 as i16, 0 as i16))
    flow.y = y + height + bottom
    flow.margin = web_margin_join(WebMargin(0, 0), bottom)
    flow.first = out.fragment_count
    flow.first_line_ended = true
    flow.forced_line = true
    return 0

unsafe fn web_generated_flow(doc: ptr<WebLayout>, flow: ptr<WebFlow>, node: i64, kind: i64) -> i64:
    let pseudo: ptr<WebPseudo> = web_pseudo_at(doc.generated, node, kind)
    if pseudo == (0 as ptr<WebPseudo>): return 0
    let after: i64 = 0
    if kind == WEB_AFTER: after = web_subtree_end(doc.output, node) - 1
    let item: WebTextStyle = WebTextStyle(node, &pseudo.style, kind, after)
    let text: ptr<char> = doc.generated.text.data as ptr<char>
    if pseudo.length > 0: text = text + pseudo.start
    if pseudo.style.display != WEB_INLINE and pseudo.style.display != WEB_BOXLESS: return web_generated_block(doc, flow, item, text, pseudo.length)
    return web_text(doc, flow, item, text, pseudo.length)

unsafe fn web_intrinsic_text(doc: ptr<WebLayout>, node: i64, limit: i64) -> i64:
    let out: ptr<CssLayoutContext> = doc.output
    let style: ptr<BrowserStyle> = &doc.styles[node]
    if web_size_contained(doc, node, WEB_CONTAIN_SIZE | WEB_CONTAIN_INLINE_SIZE): return min(limit, style.intrinsic_width)
    let token: ptr<HtmlNode> = &out.nodes[node]
    let override: ptr<CssTextOverride> = css_text_override(doc.overrides, node)
    let width: i64 = 0
    if override != (0 as ptr<CssTextOverride>):
        width = web_measure(doc.metrics, style, &override.text[0], override.length).width
    elif token.kind == HTML_TEXT_NODE:
        if token.text_length > 4096: return limit
        let length: i64 = html_decode_text_range(out.html_source as ptr<char>, doc.source_length, token, 0, doc.scratch, doc.scratch_capacity)
        if length > 0: width = web_measure(doc.metrics, style, doc.scratch, length).width
    else:
        let child: i64 = web_box_child(doc, node, out.nodes[node].first_child)
        while child >= 0:
            let item: ptr<HtmlNode> = &out.nodes[child]
            if doc.styles[child].display != 0 and not web_out_of_flow(doc.styles[child].position):
                # shortcut: simple text-only fit-content boxes, including the default button.
                if item.kind != HTML_TEXT_NODE or item.text_length > 4096: return limit
                let length: i64 = html_decode_text_range(out.html_source as ptr<char>, doc.source_length, item, 0, doc.scratch, doc.scratch_capacity)
                if length > 0: width += web_measure(doc.metrics, &doc.styles[child], doc.scratch, length).width
            child = web_box_next(doc, node, child)
    let block_width: i64 = 0
    for kind in WEB_BEFORE..WEB_AFTER + 1:
        let pseudo: ptr<WebPseudo> = web_pseudo_at(doc.generated, node, kind)
        if pseudo == (0 as ptr<WebPseudo>): continue
        let generated: i64 = 0
        if pseudo.length > 0:
            let text: ptr<char> = (doc.generated.text.data as ptr<char>) + pseudo.start
            generated = web_measure(doc.metrics, &pseudo.style, text, pseudo.length).width
        if pseudo.style.display != WEB_INLINE and pseudo.style.display != WEB_BOXLESS:
            let pixels: i64 = web_pixels(pseudo.style.width, limit, doc.math)
            if pixels >= 0: generated = pixels * PANGO_SCALE
            block_width = max(block_width, generated)
        else: width += generated
    if width > 0 and (style.indent_mode & WEB_INDENT_HANGING) == 0:
        width += web_inset_pixels(style.indent, 0, doc.math) * PANGO_SCALE
    width = max(width, block_width)
    if width == 0 and override == (0 as ptr<CssTextOverride>) and token.kind != HTML_TEXT_NODE and token.first_child < 0: return 1
    return min(limit, (width + PANGO_SCALE - 1) / PANGO_SCALE)

unsafe fn web_hide_item(out: ptr<CssLayoutContext>, node: i64, depth: i64) -> i64:
    out.boxes[node].hidden = true
    return css_hide_subtree(out, node, depth + 1)

unsafe fn web_anonymous_item(doc: ptr<WebLayout>, node: i64) -> bool:
    let out: ptr<CssLayoutContext> = doc.output
    let token: ptr<HtmlNode> = &out.nodes[node]
    if token.kind != HTML_TEXT_NODE: return false
    let text: ptr<char> = (out.html_source as ptr<char>) + token.text_start
    let i: i64 = 0
    while i < token.text_length and css_space(text[i]): i += 1
    if i == token.text_length: return false
    if text[i] != '&': return true
    let length: i64 = html_decode_text_range(out.html_source as ptr<char>, doc.source_length, token, i, doc.scratch, doc.scratch_capacity)
    if length < 0: return true
    for j in 0..length:
        if not css_space(doc.scratch[j]): return true
    return false

unsafe fn web_flex_width(doc: ptr<WebLayout>, child: i64, available: i64, main_axis: bool) -> WebFlexItem:
    let style: ptr<BrowserStyle> = &doc.styles[child]
    let edge: i64 = web_pixels(style.padding[1], available, doc.math) + web_pixels(style.padding[3], available, doc.math) + web_border_edge(style, 1) + web_border_edge(style, 3)
    let margin: i64 = web_margin(style, 1, available, doc.math) + web_margin(style, 3, available, doc.math)
    let extra: i64 = edge
    if style.border_box: extra = 0
    let width: i64 = WEB_AUTO
    if main_axis: width = web_pixels(style.basis, available, doc.math)
    if width < 0: width = web_pixels(style.width, available, doc.math)
    if width < 0:
        let content: i64 = WEB_AUTO
        let node: ptr<HtmlNode> = &doc.output.nodes[child]
        let video: bool = html_name_equal(doc.output.html_source, node, "video")
        if video or html_name_equal(doc.output.html_source, node, "img"):
            if not style.width_set: content = web_attr_pixels(doc, child, "width")
            if content < 0:
                if web_size_contained(doc, child, WEB_CONTAIN_SIZE | WEB_CONTAIN_INLINE_SIZE): content = style.intrinsic_width
                else:
                    let image: ptr<BrowserImage> = browser_image_at(doc.images, child)
                    if image != (0 as ptr<BrowserImage>): content = image.width
                    elif video: content = 300
            if content >= 0 and not main_axis: content = min(content, max(0, available - edge - margin))
        if content < 0: content = web_intrinsic_text(doc, child, max(1, available - edge - margin))
        width = content + edge
    else: width += extra
    let low: i64 = max(edge, web_pixels(style.min_width, available, doc.math) + extra) + margin
    let high: i64 = web_pixels(style.max_width, available, doc.math)
    if high < 0: high = 2147483647
    else: high = max(low, high + extra + margin)
    width += margin
    return WebFlexItem(width, max(0, width - margin - edge), low, high, max(low, min(high, width)), -1, 0, 0, 0, 0, false)

fn web_justify(mode: i64, space: i64, count: i64, index: i64) -> i64:
    if mode == WEB_ALIGN_CENTER: return space / 2
    if mode == WEB_ALIGN_END: return space
    if mode == WEB_JUSTIFY_BETWEEN and count > 1: return space * index / (count - 1)
    if mode == WEB_JUSTIFY_AROUND: return space * (index * 2 + 1) / (count * 2)
    if mode == WEB_JUSTIFY_EVENLY: return space * (index + 1) / (count + 1)
    return 0

fn web_flex_share(space: i64, weight: i64, total: i64) -> i64:
    if weight == 0: return 0
    if abs(space) <= 9223372036854775807 / weight: return space * weight / total
    # Large rows can exceed the integer product range, but not the pixel result.
    return (((space as f64) * (weight as f64)) / (total as f64)) as i64

unsafe fn web_item_align(doc: ptr<WebLayout>, child: i64, parent: ptr<BrowserStyle>) -> i64:
    let align: i64 = doc.styles[child].align_self
    if align == WEB_AUTO: return parent.align_items
    return align

unsafe fn web_replaced_item(out: ptr<CssLayoutContext>, child: i64) -> bool:
    return html_name_equal(out.html_source, &out.nodes[child], "img") or html_name_equal(out.html_source, &out.nodes[child], "video")

unsafe fn web_flex_stretch_width(doc: ptr<WebLayout>, child: i64, parent: ptr<BrowserStyle>) -> bool:
    let style: ptr<BrowserStyle> = &doc.styles[child]
    return web_item_align(doc, child, parent) == WEB_ALIGN_STRETCH and style.width == WEB_AUTO and style.margin[1] != WEB_MARGIN_AUTO and style.margin[3] != WEB_MARGIN_AUTO and not web_replaced_item(doc.output, child)

unsafe fn web_flex_measure(doc: ptr<WebLayout>, child: i64, area: WebBlock, depth: i64, unclamped: bool) -> i64:
    let out: ptr<CssLayoutContext> = doc.output
    if buffer_reserve(doc.flex_measures, out.node_count) < 0 or buffer_reserve(doc.measure_boxes, out.node_count) < 0: return -12
    # Reuse one sizing context per node for this layout pass; probes never publish geometry.
    let measurements: ptr<WebFlexMeasure> = buffer_data(doc.flex_measures)
    let cached: WebFlexMeasure = measurements[child]
    if cached.valid and cached.width == area.width and cached.basis == area.basis and cached.height_basis == area.height_basis and (cached.unclamped and unclamped or not cached.unclamped and not unclamped):
        return cached.height
    let measuring: bool = doc.measuring
    let prior: i64 = doc.flex_probe
    let boxes: ptr<CssLayoutBox> = out.boxes
    let fragments: i64 = out.fragment_count
    let text: i64 = out.text_length
    out.boxes = buffer_data(doc.measure_boxes)
    doc.measuring = true
    doc.flex_probe = -1
    if unclamped: doc.flex_probe = child
    let status: i64 = web_flex_place(doc, child, area, depth)
    let height: i64 = out.boxes[child].height
    out.boxes = boxes
    out.fragment_count = fragments
    out.text_length = text
    doc.flex_probe = prior
    doc.measuring = measuring
    if status < 0: return status
    measurements[child] = WebFlexMeasure(area.width, area.basis, area.height_basis, height, unclamped, true)
    return height

unsafe fn web_flex_height(doc: ptr<WebLayout>, child: i64, width: i64, basis: i64, height: i64, depth: i64, item: ptr<WebFlexItem>) -> i64:
    let style: ptr<BrowserStyle> = &doc.styles[child]
    let edge: i64 = web_pixels(style.padding[0], basis, doc.math) + web_pixels(style.padding[2], basis, doc.math) + web_border_edge(style, 0) + web_border_edge(style, 2)
    let margin: i64 = web_margin(style, 0, basis, doc.math) + web_margin(style, 2, basis, doc.math)
    let extra: i64 = edge
    if style.border_box: extra = 0
    let low: i64 = max(edge, web_definite_length(style.min_height, height, doc.math) + extra)
    let high: i64 = web_definite_length(style.max_height, height, doc.math)
    if high < 0: high = 2147483647
    else: high = max(low, high + extra)
    let size: i64 = web_definite_length(style.basis, height, doc.math)
    if size < 0: size = web_definite_length(style.height, height, doc.math)
    if size >= 0: size += extra
    else:
        size = web_flex_measure(doc, child, WebBlock(0, 0, width, basis, true, WEB_AUTO, height, WebMargin(-1, 0)), depth, true)
        if size < 0: return size
    item[0] = WebFlexItem(size + margin, max(0, size - edge), low + margin, high + margin, max(low, min(high, size)) + margin, -1, 0, 0, 0, 0, false)
    return 0

unsafe fn web_flex_distribute(doc: ptr<WebLayout>, items: ptr<WebFlexItem>, first: i64, line: ptr<WebFlexLine>, axis: ptr<WebFlexAxis>) -> i64:
    if axis.main < 0: return 0
    let grow: bool = line.used < axis.main
    let fixed: i64 = axis.gap * (line.count - 1)
    let occupied: i64 = fixed
    let child: i64 = first
    while child != line.after:
        let item: ptr<WebFlexItem> = &items[child]
        let style: ptr<BrowserStyle> = &doc.styles[child]
        item.frozen = (grow and (style.grow == 0 or item.basis > item.size)) or (not grow and (style.shrink == 0 or item.basis < item.size))
        if item.frozen: occupied += item.size
        else: occupied += item.basis
        child = item.next
    let initial: i64 = axis.main - occupied
    # shortcut: bound redistribution for documents with many distinct min/max sizes.
    for pass in 0..16:
        let remaining: i64 = web_current(doc)
        if remaining < 0: return remaining
        let factors: i64 = 0
        let weight: i64 = 0
        occupied = fixed
        child = first
        while child != line.after:
            let item: ptr<WebFlexItem> = &items[child]
            let style: ptr<BrowserStyle> = &doc.styles[child]
            if item.frozen: occupied += item.size
            else:
                occupied += item.basis
                if grow:
                    factors += style.grow
                    weight += style.grow
                else:
                    factors += style.shrink
                    weight += style.shrink * item.inner
            child = item.next
        if factors == 0:
            line.used = occupied
            return 0
        let space: i64 = axis.main - occupied
        if factors < 100:
            let fractional: i64 = web_flex_share(initial, factors, 100)
            if abs(fractional) < abs(space): space = fractional
        if grow: space = max(0, space)
        else: space = min(0, space)
        let distributed: i64 = 0
        let violation: i64 = 0
        line.used = fixed
        child = first
        while child != line.after:
            let item: ptr<WebFlexItem> = &items[child]
            if not item.frozen:
                let share: i64 = doc.styles[child].grow
                if not grow: share = doc.styles[child].shrink * item.inner
                let delta: i64 = 0
                if share > 0: delta = web_flex_share(space, distributed + share, weight) - web_flex_share(space, distributed, weight)
                distributed += share
                let proposed: i64 = item.basis + delta
                item.size = max(item.minimum, min(item.maximum, proposed))
                item.violation = item.size - proposed
                violation += item.violation
            line.used += item.size
            child = item.next
        if violation == 0: return 0
        child = first
        while child != line.after:
            let item: ptr<WebFlexItem> = &items[child]
            if (violation > 0 and item.violation > 0) or (violation < 0 and item.violation < 0): item.frozen = true
            child = item.next
    return 0

unsafe fn web_flex_place(doc: ptr<WebLayout>, child: i64, area: WebBlock, depth: i64) -> i64:
    let out: ptr<CssLayoutContext> = doc.output
    if out.nodes[child].kind == HTML_ELEMENT: return web_block(doc, child, area, depth + 1, 0 as ptr<i64>)
    let flow: WebFlow = WebFlow(area.x, area.y, max(1, area.width), 0, out.fragment_count, 0, 0, WebMargin(0, 0), doc.styles[child].align, false, area.height, false, 0, 0, 0, false, false)
    web_set_indent(doc, &flow, &doc.styles[child])
    let status: i64 = web_text_node(doc, &flow, child)
    if status < 0: return status
    web_flush(doc, &flow)
    let height: i64 = flow.y - area.y
    if area.height >= 0: height = area.height
    out.boxes[child] = CssLayoutBox(area.x, area.y, area.width, height, false)
    return max(flow.y - area.y, height)

unsafe fn web_flex_main(doc: ptr<WebLayout>, items: ptr<WebFlexItem>, first: i64, line: ptr<WebFlexLine>, axis: ptr<WebFlexAxis>, area: WebBlock, depth: i64) -> i64:
    let out: ptr<CssLayoutContext> = doc.output
    let parent: ptr<BrowserStyle> = &doc.styles[web_box_parent(out.nodes, doc.styles, first)]
    let main: i64 = axis.main
    if main < 0: main = line.used
    let free: i64 = max(0, main - line.used)
    let leading: i64 = 3
    if axis.column: leading = 0
    if axis.reverse: leading = (leading + 2) % 4
    let trailing: i64 = (leading + 2) % 4
    let auto_margins: i64 = 0
    let child: i64 = first
    while child != line.after:
        let style: ptr<BrowserStyle> = &doc.styles[child]
        if style.margin[leading] == WEB_MARGIN_AUTO: auto_margins += 1
        if style.margin[trailing] == WEB_MARGIN_AUTO: auto_margins += 1
        child = items[child].next
    let used: i64 = 0
    child = first
    let index: i64 = 0
    let auto_index: i64 = 0
    while child != line.after:
        if index % 64 == 0:
            let remaining: i64 = web_current(doc)
            if remaining < 0: return remaining
        let item: ptr<WebFlexItem> = &items[child]
        let style: ptr<BrowserStyle> = &doc.styles[child]
        if style.margin[leading] == WEB_MARGIN_AUTO: auto_index += 1
        let offset: i64 = used
        if auto_margins > 0: offset += free * auto_index / auto_margins
        else: offset += web_justify(parent.justify, free, line.count, index)
        if style.margin[trailing] == WEB_MARGIN_AUTO: auto_index += 1
        if axis.reverse: offset = main - offset - item.size
        let target: WebBlock = area
        if axis.column:
            let align: i64 = web_item_align(doc, child, parent)
            let stretch: bool = web_flex_stretch_width(doc, child, parent)
            target.width = item.width
            if stretch: target.width = max(item.min_width, min(item.max_width, area.width))
            let room: i64 = max(0, area.width - target.width)
            let auto_left: bool = style.margin[3] == WEB_MARGIN_AUTO
            let auto_right: bool = style.margin[1] == WEB_MARGIN_AUTO
            if auto_left or auto_right:
                if auto_left:
                    if auto_right: target.x += room / 2
                    else: target.x += room
            elif align == WEB_ALIGN_CENTER: target.x += room / 2
            elif (align == WEB_ALIGN_END and axis.wrap != 2) or (align != WEB_ALIGN_END and axis.wrap == 2): target.x += room
            target.y += offset
            # A measured auto size is not a definite height for descendants.
            let definite: bool = area.height_basis >= 0 or item.size != item.basis or web_definite_length(style.basis, WEB_AUTO, doc.math) >= 0
            if definite:
                target.height = max(0, item.size - web_margin(style, 0, area.basis, doc.math) - web_margin(style, 2, area.basis, doc.math))
        else:
            target.x += offset
            target.width = item.size
            target.height = WEB_AUTO
            if style.height == WEB_AUTO and web_item_align(doc, child, parent) == WEB_ALIGN_STRETCH and style.margin[0] != WEB_MARGIN_AUTO and style.margin[2] != WEB_MARGIN_AUTO and not web_replaced_item(out, child):
                target.height = max(0, area.height - web_margin(style, 0, area.basis, doc.math) - web_margin(style, 2, area.basis, doc.math))
        let status: i64 = web_flex_place(doc, child, target, depth)
        if status < 0: return status
        used += item.size + axis.gap
        child = item.next
        index += 1
    return 0

unsafe fn web_flex_layout(doc: ptr<WebLayout>, node: i64, flow: ptr<WebFlow>, depth: i64, height: i64, minimum: i64) -> i64:
    let out: ptr<CssLayoutContext> = doc.output
    let style: ptr<BrowserStyle> = &doc.styles[node]
    if buffer_reserve(doc.flex_items, out.node_count) < 0 or buffer_reserve(doc.flex_lines, out.node_count) < 0: return -12
    let items: ptr<WebFlexItem> = buffer_data(doc.flex_items)
    let lines: ptr<WebFlexLine> = buffer_data(doc.flex_lines)
    let column: bool = (style.flex_direction & 1) != 0
    let row_gap: i64 = web_pixels(style.row_gap, max(0, height), doc.math)
    let column_gap: i64 = web_pixels(style.column_gap, flow.width, doc.math)
    let axis: WebFlexAxis = WebFlexAxis(column, style.flex_direction >= 2, style.flex_wrap, flow.width, max(height, minimum), column_gap, row_gap)
    if column:
        axis.main = height
        axis.cross = flow.width
        axis.gap = row_gap
        axis.line_gap = column_gap
    let child: i64 = web_box_child(doc, node, out.nodes[node].first_child)
    let first: i64 = -1
    let last: i64 = -1
    while child >= 0:
        let remaining: i64 = web_current(doc)
        if remaining < 0: return remaining
        if doc.styles[child].display == 0:
            let hidden: i64 = web_hide_item(out, child, depth)
            if hidden < 0: return hidden
        elif web_out_of_flow(doc.styles[child].position):
            # shortcut: use the content origin for auto insets until flex static alignment is supported.
            web_defer_positioned(doc, child, flow.x, flow.y)
        elif out.nodes[child].kind == HTML_ELEMENT or web_anonymous_item(doc, child):
            let size: WebFlexItem = web_flex_width(doc, child, flow.width, not column)
            if column:
                let width: i64 = size.size
                if web_flex_stretch_width(doc, child, style):
                    if axis.wrap != 0 and axis.main >= 0:
                        # shortcut: use the hypothetical width when probing a wrapping column's auto height.
                        width = size.size
                    else: width = max(size.minimum, min(size.maximum, flow.width))
                let status: i64 = web_flex_height(doc, child, width, flow.width, height, depth, &items[child])
                if status < 0: return status
                items[child].width = size.size
                items[child].min_width = size.minimum
                items[child].max_width = size.maximum
            else: items[child] = size
            if last >= 0: items[last].next = child
            else: first = child
            last = child
        child = web_box_next(doc, node, child)
    if first < 0: return 0
    let line_count: i64 = 0
    let cross: i64 = 0
    let start: i64 = first
    let tallest: i64 = 0
    while start >= 0:
        let line: ptr<WebFlexLine> = &lines[start]
        line[0] = WebFlexLine(-1, 0, 0, 0, cross)
        child = start
        while child >= 0:
            if line.count > 0:
                if axis.wrap != 0 and axis.main >= 0 and line.used + axis.gap + items[child].size > axis.main: break
                line.used += axis.gap
            line.used += items[child].size
            line.cross = max(line.cross, items[child].width)
            line.count += 1
            child = items[child].next
        line.after = child
        if axis.main < 0 and minimum > line.used:
            axis.main = minimum
            let status: i64 = web_flex_distribute(doc, items, start, line, &axis)
            axis.main = WEB_AUTO
            if status < 0: return status
        else:
            let status: i64 = web_flex_distribute(doc, items, start, line, &axis)
            if status < 0: return status
        if not column and (axis.wrap != 0 or height < 0):
            let item: i64 = start
            while item != line.after:
                let box_height: i64 = web_flex_measure(doc, item, WebBlock(0, 0, items[item].size, flow.width, true, WEB_AUTO, height, WebMargin(-1, 0)), depth, false)
                if box_height < 0: return box_height
                let child_style: ptr<BrowserStyle> = &doc.styles[item]
                line.cross = max(line.cross, box_height + web_margin(child_style, 0, flow.width, doc.math) + web_margin(child_style, 2, flow.width, doc.math))
                item = items[item].next
        cross += line.cross
        if child >= 0: cross += axis.line_gap
        tallest = max(tallest, line.used)
        line_count += 1
        start = child
    if axis.wrap == 0:
        lines[first].cross = max(cross, axis.cross)
        if column or height >= 0: lines[first].cross = axis.cross
        cross = lines[first].cross
    let extra: i64 = max(0, axis.cross - cross)
    let total: i64 = cross + extra
    let reverse_edge: i64 = total
    if column or height >= 0: reverse_edge = axis.cross
    if axis.main < 0: axis.main = max(minimum, tallest)
    let origin: i64 = flow.y
    if column: flow.y += axis.main
    else: flow.y += reverse_edge
    # Probes only need the size. Lay out descendants once at their final positions.
    if doc.measuring: return 0
    start = first
    let index: i64 = 0
    while start >= 0:
        let line: ptr<WebFlexLine> = &lines[start]
        let shift: i64 = web_justify(style.align_content, extra, line_count, index)
        let cross_size: i64 = line.cross
        if style.align_content == WEB_ALIGN_STRETCH:
            shift = extra * index / line_count
            cross_size += extra * (index + 1) / line_count - shift
        let offset: i64 = line.top + shift
        if axis.wrap == 2: offset = reverse_edge - offset - cross_size
        let fragments: i64 = out.fragment_count
        let area: WebBlock = WebBlock(flow.x, origin + offset, flow.width, flow.width, true, cross_size, height, WebMargin(-1, 0))
        if column: area = WebBlock(flow.x + offset, origin, cross_size, flow.width, true, WEB_AUTO, height, WebMargin(-1, 0))
        let status: i64 = web_flex_main(doc, items, start, line, &axis, area, depth)
        if status < 0: return status
        if not column:
            let alignment: WebRowAlignment = WebRowAlignment(origin + offset + cross_size, fragments, flow.width, height, axis.wrap == 2, 0 as ptr<i64>)
            web_align_row(doc, start, line.after, alignment)
        index += 1
        start = line.after
    flow.first = out.fragment_count
    return 0

# Distribute free space by weight; freeze tracks whose share falls below their minimum.
unsafe fn web_grid_sizes(style: ptr<BrowserStyle>, available: i64, gap: i64, columns: i64, sizes: ptr<i64>, math: ptr<WebMathView>):
    let room: i64 = max(0, available - gap * (columns - 1))
    let weights: [8]i64
    let weight: i64 = 0
    let i: i64 = 0
    while i < columns:
        let track: i64 = style.tracks[i]
        if style.columns < 0: track = style.tracks[0]
        weights[i] = track / WEB_TRACK_SCALE
        weight += weights[i]
        sizes[i] = web_pixels(track % WEB_TRACK_SCALE, available, math)
        if weights[i] == 0: room -= sizes[i]
        i += 1
    let changed: bool = true
    while changed and weight > 0:
        changed = false
        i = 0
        while i < columns:
            if weights[i] > 0 and sizes[i] * weight > room * weights[i]:
                room -= sizes[i]
                weight -= weights[i]
                weights[i] = 0
                changed = true
            i += 1
    if weight > 0:
        let part: i64 = 0
        i = 0
        while i < columns:
            if weights[i] > 0:
                let end: i64 = part + weights[i]
                sizes[i] = (room * end + weight - 1) / weight - (room * part + weight - 1) / weight
                part = end
            i += 1

unsafe fn web_grid_row_height(style: ptr<BrowserStyle>, row: i64, basis: i64, math: ptr<WebMathView>) -> i64:
    if row < style.grid_rows: return web_definite_length(style.grid_row_tracks[row], basis, math)
    return web_definite_length(style.grid_auto_row, basis, math)

unsafe fn web_columns(doc: ptr<WebLayout>, node: i64, flow: ptr<WebFlow>, depth: i64) -> i64:
    let out: ptr<CssLayoutContext> = doc.output
    let style: ptr<BrowserStyle> = &doc.styles[node]
    let grid: bool = style.display == WEB_GRID
    let table: bool = style.display == WEB_TABLE_ROW
    let gap: i64 = min(flow.width, web_pixels(style.column_gap, flow.width, doc.math))
    let row_gap: i64 = web_pixels(style.row_gap, max(0, flow.height_basis), doc.math)
    if table: row_gap = min(flow.width, row_gap)
    let child: i64 = web_box_child(doc, node, out.nodes[node].first_child)
    let count: i64 = 0
    if table or (grid and style.columns == -1):
        while child >= 0:
            if doc.styles[child].display != 0 and not web_out_of_flow(doc.styles[child].position) and out.nodes[child].kind == HTML_ELEMENT: count += 1
            child = web_box_next(doc, node, child)
    let columns: i64 = 1
    let sizes: [8]i64
    let tracks: ptr<i64> = 0 as ptr<i64>
    if grid:
        tracks = &sizes[0]
        columns = style.columns
        if columns < 0:
            let minimum: i64 = max(1, web_pixels(style.tracks[0] % WEB_TRACK_SCALE, flow.width, doc.math))
            columns = max(1, min(8, (flow.width + gap) / (minimum + gap)))
            if style.columns == -1: columns = min(columns, max(1, count))
        web_grid_sizes(style, flow.width, gap, columns, &sizes[0], doc.math)
    elif table:
        columns = max(doc.table_columns, min(128, count))
        gap = min(gap, max(0, (flow.width - columns) / max(1, columns - 1)))
    let track_width: i64 = max(1, flow.width - gap * (columns - 1))
    let x: i64 = flow.x
    let y: i64 = flow.y
    let bottom: i64 = y
    let column: i64 = 0
    let row: i64 = 0
    let row_height: i64 = WEB_AUTO
    if grid: row_height = web_grid_row_height(style, row, flow.height_basis, doc.math)
    let first: i64 = -1
    let fragments: i64 = out.fragment_count
    child = web_box_child(doc, node, out.nodes[node].first_child)
    while child >= 0:
        if child % 64 == 0:
            let remaining: i64 = web_current(doc)
            if remaining < 0: return remaining
        let item: ptr<HtmlNode> = &out.nodes[child]
        let next: i64 = web_box_next(doc, node, child)
        let child_style: ptr<BrowserStyle> = &doc.styles[child]
        if child_style.display == 0:
            let hidden: i64 = web_hide_item(out, child, depth)
            if hidden < 0: return hidden
        elif web_out_of_flow(child_style.position): web_defer_positioned(doc, child, flow.x, flow.y)
        elif item.kind == HTML_ELEMENT:
            let width: i64 = max(1, track_width / columns)
            if grid: width = sizes[column]
            elif table and track_width >= columns and column % columns < track_width % columns: width += 1
            if first < 0:
                first = child
                fragments = out.fragment_count
            let stretch: i64 = WEB_AUTO
            if row_height >= 0 and child_style.height == WEB_AUTO and web_item_align(doc, child, style) == WEB_ALIGN_STRETCH and not web_replaced_item(out, child):
                stretch = max(0, row_height - web_margin(child_style, 0, width, doc.math) - web_margin(child_style, 2, width, doc.math))
            let extent: i64
            let status: i64 = web_block(doc, child, WebBlock(x, y, width, width, false, stretch, row_height, WebMargin(-1, 0)), depth + 1, &extent)
            if status < 0: return status
            if row_height >= 0: bottom = y + row_height
            else: bottom = max(bottom, y + extent)
            x += width + gap
            column += 1
            if grid and column == columns:
                web_align_row(doc, first, next, WebRowAlignment(bottom, fragments, 0, row_height, false, tracks))
                first = -1
                y = bottom + row_gap
                x = flow.x
                column = 0
                row += 1
                row_height = web_grid_row_height(style, row, flow.height_basis, doc.math)
        elif web_anonymous_item(doc, child):
            # shortcut: anonymous items occupy their own row until inline item sizing is supported.
            if first > 0:
                web_align_row(doc, first, child, WebRowAlignment(bottom, fragments, 0, row_height, false, tracks))
                if grid:
                    y = bottom + row_gap
                    row += 1
                    row_height = web_grid_row_height(style, row, flow.height_basis, doc.math)
            first = -1
            flow.y = max(y, bottom)
            web_set_indent(doc, flow, child_style)
            let status: i64 = web_text_node(doc, flow, child)
            if status < 0: return status
            web_flush(doc, flow)
            bottom = flow.y
            if grid:
                if row_height >= 0: bottom = y + row_height
                row += 1
                row_height = web_grid_row_height(style, row, flow.height_basis, doc.math)
            y = bottom + row_gap
            x = flow.x
            column = 0
        child = next
    if first > 0:
        web_align_row(doc, first, -1, WebRowAlignment(bottom, fragments, 0, row_height, false, tracks))
        row += 1
    while row < style.grid_rows and grid:
        if row > 0: bottom += row_gap
        bottom += max(0, web_grid_row_height(style, row, flow.height_basis, doc.math))
        row += 1
    flow.y = bottom
    flow.first = out.fragment_count
    return 0

unsafe fn web_table_tracks(doc: ptr<WebLayout>, table: i64) -> i64:
    let out: ptr<CssLayoutContext> = doc.output
    let row: i64 = web_box_child(doc, table, out.nodes[table].first_child)
    let group: i64 = -1
    let widest: i64 = 1
    while row >= 0:
        let item: ptr<HtmlNode> = &out.nodes[row]
        if doc.styles[row].display != 0 and not web_out_of_flow(doc.styles[row].position) and item.kind == HTML_ELEMENT:
            if doc.styles[row].display == WEB_TABLE_ROW:
                let cells: i64 = 0
                let cell: i64 = web_box_child(doc, row, item.first_child)
                while cell >= 0 and cells < 128:
                    if out.nodes[cell].kind == HTML_ELEMENT and doc.styles[cell].display != 0 and not web_out_of_flow(doc.styles[cell].position): cells += 1
                    cell = web_box_next(doc, row, cell)
                widest = max(widest, cells)
            elif group < 0 and item.first_child >= 0 and web_table_group(doc.styles[row].display):
                group = row
                row = web_box_child(doc, group, item.first_child)
                if row >= 0: continue
                row = group
                group = -1
        let parent: i64 = table
        if group >= 0: parent = group
        row = web_box_next(doc, parent, row)
        if row < 0 and group >= 0:
            row = web_box_next(doc, table, group)
            group = -1
    return widest

unsafe fn web_overflow_propagates(doc: ptr<WebLayout>, node: i64) -> bool:
    let style: ptr<BrowserStyle> = &doc.styles[node]
    let out: ptr<CssLayoutContext> = doc.output
    let parent: i64 = out.nodes[node].parent
    if parent == 0 and html_name_equal(out.html_source, &out.nodes[node], "html"): return true
    if parent <= 0 or style.containment != 0 or not html_name_equal(out.html_source, &out.nodes[node], "body"): return false
    let root: ptr<BrowserStyle> = &doc.styles[parent]
    if out.nodes[parent].parent != 0 or root.overflow[0] != 0 or root.overflow[1] != 0 or root.containment != 0 or not html_name_equal(out.html_source, &out.nodes[parent], "html"): return false
    let child: i64 = out.nodes[parent].first_child
    while child >= 0 and child != node:
        if out.nodes[child].kind == HTML_ELEMENT and doc.styles[child].display != 0 and html_name_equal(out.html_source, &out.nodes[child], "body"): return false
        child = out.nodes[child].next_sibling
    return true

unsafe fn web_overflow_boundary(doc: ptr<WebLayout>, node: i64) -> bool:
    let style: ptr<BrowserStyle> = &doc.styles[node]
    return (style.overflow[0] >= WEB_OVERFLOW_HIDDEN or style.overflow[1] >= WEB_OVERFLOW_HIDDEN) and not web_overflow_propagates(doc, node)

# Report the signed extent separately from layout errors.
unsafe fn web_block(doc: ptr<WebLayout>, node: i64, area: WebBlock, depth: i64, extent: ptr<i64>) -> i64:
    if depth > 128: return -22
    let style: ptr<BrowserStyle> = &doc.styles[node]
    let out: ptr<CssLayoutContext> = doc.output
    let left: i64 = web_margin(style, 3, area.basis, doc.math)
    let right: i64 = web_margin(style, 1, area.basis, doc.math)
    let out_of_flow: bool = web_out_of_flow(style.position)
    let top: i64 = web_margin(style, 0, area.basis, doc.math)
    let bottom: i64 = web_margin(style, 2, area.basis, doc.math)
    let pad_left: i64 = web_pixels(style.padding[3], area.basis, doc.math)
    let pad_right: i64 = web_pixels(style.padding[1], area.basis, doc.math)
    let pad_top: i64 = web_pixels(style.padding[0], area.basis, doc.math)
    let pad_bottom: i64 = web_pixels(style.padding[2], area.basis, doc.math)
    let border_top: i64 = web_border_edge(style, 0)
    let border_left: i64 = web_border_edge(style, 3)
    let horizontal: i64 = pad_left + pad_right + border_left + web_border_edge(style, 1)
    let vertical: i64 = pad_top + pad_bottom + border_top + web_border_edge(style, 2)
    let available: i64 = max(0, area.width - left - right)
    let image_tag: bool = html_name_equal(out.html_source, &out.nodes[node], "img")
    let video_tag: bool = html_name_equal(out.html_source, &out.nodes[node], "video")
    let width: i64 = web_pixels(style.width, area.basis, doc.math)
    if width >= 0 and not style.border_box: width += horizontal
    let image_height: i64 = WEB_AUTO
    let contain_width: bool = web_size_contained(doc, node, WEB_CONTAIN_SIZE | WEB_CONTAIN_INLINE_SIZE)
    let contain_height: bool = contain_width and (style.containment & WEB_CONTAIN_SIZE) != 0
    if image_tag:
        image_height = web_definite_length(style.height, area.height_basis, doc.math)
        if image_height >= 0 and style.border_box: image_height = max(0, image_height - vertical)
        if image_height < 0 and not style.height_set: image_height = web_attr_pixels(doc, node, "height")
        if width < 0:
            let requested: i64 = WEB_AUTO
            if not style.width_set: requested = web_attr_pixels(doc, node, "width")
            if requested >= 0: width = requested + horizontal
            else:
                let image: ptr<BrowserImage> = browser_image_at(doc.images, node)
                if contain_width: width = style.intrinsic_width + horizontal
                elif image != (0 as ptr<BrowserImage>):
                    if image_height < 0: width = image.width + horizontal
                    else: width = image_height * image.width / image.height + horizontal
        if width >= 0 and not out_of_flow: width = min(available, width)
    elif video_tag:
        if width < 0:
            let requested: i64 = WEB_AUTO
            if not style.width_set: requested = web_attr_pixels(doc, node, "width")
            if requested < 0 and contain_width: requested = style.intrinsic_width
            if requested < 0:
                let poster: ptr<BrowserImage> = browser_image_at(doc.images, node)
                if poster != (0 as ptr<BrowserImage>): requested = poster.width
                else: requested = 300
            width = requested + horizontal
        # Auto-sized media follows the containing block on narrow screens.
        if not out_of_flow and (not style.width_set or style.width == WEB_AUTO): width = min(available, width)
    elif width == WEB_FIT or (width == WEB_AUTO and out_of_flow and (style.inset[1] == WEB_INSET_AUTO or style.inset[3] == WEB_INSET_AUTO)):
        # shortcut: use the text-only intrinsic width for shrink-to-fit positioned boxes.
        width = web_intrinsic_text(doc, node, max(1, available - horizontal)) + horizontal
    if area.fill: width = available
    if width < 0: width = available
    let min_width: i64 = web_pixels(style.min_width, area.basis, doc.math)
    let max_width: i64 = web_pixels(style.max_width, area.basis, doc.math)
    if not style.border_box:
        min_width += horizontal
        if max_width >= 0: max_width += horizontal
    if max_width >= 0: width = min(width, max_width)
    width = max(horizontal, max(min_width, width))
    let x: i64 = area.x + left
    let extra: i64 = max(0, available - width)
    if not out_of_flow and style.margin[3] == WEB_MARGIN_AUTO:
        if style.margin[1] == WEB_MARGIN_AUTO: x += extra / 2
        else: x += extra
    let y: i64 = area.y + web_margin_delta(area.adjoining, top)
    out.boxes[node] = CssLayoutBox(x, y, width, 0, false)
    let inside: WebFlow = WebFlow(x + border_left + pad_left, y + border_top + pad_top, max(1, width - horizontal), 0, out.fragment_count, 0, 0, WebMargin(0, 0), style.align, false, WEB_AUTO, false, 0, 0, 0, false, false)
    if not image_tag and not video_tag: web_set_indent(doc, &inside, style)
    # shortcut: empty boxes and trailing parent/child margins still need collapse across their shared edge.
    let independent: bool = web_containment_applies(out, doc.styles, node, WEB_CONTAIN_LAYOUT | WEB_CONTAIN_PAINT) or style.float_side != 0 or web_overflow_boundary(doc, node)
    if area.adjoining.positive >= 0 and style.display == WEB_BLOCK and pad_top == 0 and border_top == 0 and not independent and not image_tag and not video_tag and out.nodes[node].parent > 0 and not html_name_equal(out.html_source, &out.nodes[node], "caption"):
        inside.collapse_top = true
        inside.margin = web_margin_join(area.adjoining, top)
    let height: i64 = web_definite_length(style.height, area.height_basis, doc.math)
    let minimum: i64 = max(0, web_definite_length(style.min_height, area.height_basis, doc.math))
    let maximum: i64 = web_definite_length(style.max_height, area.height_basis, doc.math)
    # A flex basis is measured before this item's own min/max constraints.
    if doc.flex_probe == node:
        minimum = 0
        maximum = WEB_AUTO
    if not style.border_box:
        if height >= 0: height += vertical
        minimum += vertical
        if maximum >= 0: maximum += vertical
    if area.height >= 0: height = area.height
    if height < 0 and contain_height:
        let content: i64 = style.intrinsic_height
        let ratio: i64 = style.aspect
        if image_tag: ratio = web_image_aspect(doc, node, style)
        if ratio > 0:
            let inline: i64 = width - horizontal
            if style.border_box: inline = width
            let preferred: i64 = min(4096, (inline * 10000 + ratio / 2) / ratio)
            if style.border_box: preferred = max(0, preferred - vertical)
            content = max(content, preferred)
        if image_tag and image_height >= 0: content = image_height
        elif video_tag and not style.height_set:
            let requested: i64 = web_attr_pixels(doc, node, "height")
            if requested >= 0: content = requested
        height = content + vertical
    if height >= 0:
        if maximum >= 0: height = min(maximum, height)
        height = max(vertical, max(minimum, height))
        inside.height_basis = height - vertical
        if doc.measuring and not inside.collapse_top:
            out.boxes[node].height = height
            if extent != (0 as ptr<i64>): extent[0] = y - area.y + height + bottom
            return 0
    if not doc.measuring and doc.positions != (0 as ptr<WebPositionLayout>):
        let position: ptr<WebPositionLayout> = &doc.positions[node]
        position.block = true
        position.percentage_width = area.basis
        position.content_width = width - horizontal
        position.content_height = inside.height_basis
    let status: i64 = 0
    if image_tag:
        let image: ptr<BrowserImage> = browser_image_at(doc.images, node)
        if image != (0 as ptr<BrowserImage>):
            inside.width = width - horizontal
            if height < 0:
                if image_height < 0:
                    image_height = 0
                    if contain_width: image_height = image.height
                    elif inside.width > 0: image_height = max(1, inside.width * image.height / image.width)
                height = min(4096, image_height) + vertical
                if maximum >= 0: height = min(maximum, height)
                height = max(vertical, max(minimum, height))
            image_height = height - vertical
        status = web_image(doc, &inside, node, image_height)
    elif video_tag:
        # Video is replaced content; its source/fallback nodes never produce runs.
        status = css_hide_subtree(out, node, depth)
    elif style.display == WEB_FLEX:
        let flex_height: i64 = WEB_AUTO
        if height >= 0: flex_height = height - vertical
        status = web_flex_layout(doc, node, &inside, depth, flex_height, max(0, minimum - vertical))
    elif style.display == WEB_GRID or style.display == WEB_TABLE_ROW:
        status = web_columns(doc, node, &inside, depth)
    elif style.display == WEB_TABLE:
        let prior: i64 = doc.table_columns
        doc.table_columns = web_table_tracks(doc, node)
        status = web_contents(doc, node, &inside, depth)
        doc.table_columns = prior
    else:
        status = web_contents(doc, node, &inside, depth)
    if status < 0: return status
    web_flush(doc, &inside)
    y += inside.leading
    let content: i64 = inside.y - (y + border_top + pad_top)
    if height < 0 and style.aspect > 0 and not image_tag:
        let size: i64 = max(0, width - horizontal)
        if style.border_box: size = width
        let preferred: i64 = min(4096, (size * 10000 + style.aspect / 2) / style.aspect)
        if not style.border_box: preferred += vertical
        height = max(preferred, content + vertical)
    if video_tag and height < 0:
        if not style.height_set: content = web_attr_pixels(doc, node, "height")
        else: content = WEB_AUTO
        if content < 0:
            let poster: ptr<BrowserImage> = browser_image_at(doc.images, node)
            content = max(1, (width - horizontal) / 2)
            if poster != (0 as ptr<BrowserImage>): content = max(1, (width - horizontal) * poster.height / poster.width)
            if contain_width:
                content = 150
                if poster != (0 as ptr<BrowserImage>): content = poster.height
    if height < 0: height = content + vertical
    if maximum >= 0: height = min(maximum, height)
    height = max(vertical, max(height, minimum))
    out.boxes[node] = CssLayoutBox(x, y, width, height, false)
    if not doc.measuring and doc.cssom_edges != (0 as ptr<WebBoxEdges>):
        doc.cssom_edges[node] = WebBoxEdges(horizontal, vertical, true)
    if not doc.measuring and doc.overflow_clips != (0 as ptr<WebOverflowClip>): doc.overflow_clips[node].basis = area.basis
    if not doc.measuring and style.display == WEB_GRID and inside.y > y + height:
        if buffer_push(doc.grid_overflow, WebGridOverflow(node, inside.y - y)) < 0: return -12
    if video_tag and width > horizontal and height > vertical:
        if out.fragment_count >= out.fragment_capacity: return -7
        let w: i64 = width - horizontal
        let h: i64 = height - vertical
        out.fragments[out.fragment_count] = CssFlowFragment(node, out.text_length, 0, inside.x, inside.y, 0, inside.x, inside.y, w, h, w, h, h, 0, 0, CssImageEdges(0 as i16, 0 as i16, 0 as i16, 0 as i16))
        out.fragment_count += 1
    if extent != (0 as ptr<i64>): extent[0] = y - area.y + height + bottom
    return 0

unsafe fn web_text_node(doc: ptr<WebLayout>, flow: ptr<WebFlow>, node: i64) -> i64:
    let out: ptr<CssLayoutContext> = doc.output
    let token: ptr<HtmlNode> = &out.nodes[node]
    let length: i64 = html_decode_text_range(out.html_source as ptr<char>, doc.source_length, token, 0, doc.scratch, doc.scratch_capacity)
    if length < 0: return length
    let start: i64 = 0
    if length > 0 and not token.xml and out.nodes[token.parent].first_child == node and html_name_equal(out.html_source, &out.nodes[token.parent], "pre"):
        if doc.scratch[0] == '\r': start += 1
        if start < length and doc.scratch[start] == '\n': start += 1
    return web_node_text(doc, flow, node, doc.scratch + start, length - start)

unsafe fn web_contents(doc: ptr<WebLayout>, node: i64, flow: ptr<WebFlow>, depth: i64) -> i64:
    if depth > 128: return -22
    let out: ptr<CssLayoutContext> = doc.output
    let before: i64 = web_generated_flow(doc, flow, node, WEB_BEFORE)
    if before < 0: return before
    let override: ptr<CssTextOverride> = css_text_override(doc.overrides, node)
    if override != (0 as ptr<CssTextOverride>):
        let hidden: i64 = css_hide_subtree(out, node, depth)
        if hidden < 0: return hidden
        let status: i64 = web_node_text(doc, flow, node, &override.text[0], override.length)
        if status < 0: return status
        return web_generated_flow(doc, flow, node, WEB_AFTER)
    let child: i64 = out.nodes[node].first_child
    while child >= 0:
        if child % 64 == 0:
            let remaining: i64 = web_current(doc)
            if remaining < 0: return remaining
        let token: ptr<HtmlNode> = &out.nodes[child]
        let style: ptr<BrowserStyle> = &doc.styles[child]
        if style.display == 0:
            out.boxes[child].hidden = true
            let hidden: i64 = css_hide_subtree(out, child, depth + 1)
            if hidden < 0: return hidden
        elif style.display == WEB_BOXLESS:
            let status: i64 = web_contents(doc, child, flow, depth + 1)
            if status < 0: return status
        elif web_out_of_flow(style.position):
            # shortcut: auto insets follow the flow cursor, not hypothetical box alignment.
            let x: i64 = web_inline_cursor(out, flow)
            let y: i64 = flow.y
            if style.display != WEB_INLINE:
                x = flow.x
                if flow.first < out.fragment_count: y += max(1, flow.ascent + flow.descent)
            web_defer_positioned(doc, child, x, y)
        elif token.kind == HTML_TEXT_NODE:
            let status: i64 = web_text_node(doc, flow, child)
            if status < 0: return status
        elif html_name_equal(out.html_source, token, "br"):
            web_line_break(doc, flow, style)
        elif style.display != WEB_INLINE or html_name_equal(out.html_source, token, "video"):
            web_flush(doc, flow)
            let adjoining: WebMargin = flow.margin
            if style.float_side != 0:
                adjoining = WebMargin(-1, 0)
                flow.collapse_top = false
            let extent: i64
            let status: i64 = web_block(doc, child, WebBlock(flow.x, flow.y, flow.width, flow.width, false, WEB_AUTO, flow.height_basis, adjoining), depth + 1, &extent)
            if status < 0: return status
            if flow.collapse_top:
                flow.leading = out.boxes[child].y - flow.y
                flow.collapse_top = false
            flow.y += extent
            flow.margin = WebMargin(0, 0)
            if style.float_side == 0: flow.margin = web_margin_join(flow.margin, web_margin(style, 2, flow.width, doc.math))
            flow.first = out.fragment_count
            flow.first_line_ended = true
            flow.forced_line = true
        elif html_name_equal(out.html_source, token, "img"):
            let status: i64 = web_image(doc, flow, child, -2)
            if status < 0: return status
        else:
            let first: i64 = out.fragment_count
            let positioned: bool = (style.position == WEB_POSITION_RELATIVE or style.position == WEB_POSITION_STICKY) and not doc.measuring
            if positioned: out.boxes[child].x = web_inline_cursor(out, flow)
            out.boxes[child].y = flow.y
            let status: i64 = web_contents(doc, child, flow, depth + 1)
            if status < 0: return status
            if positioned:
                doc.positions[child].first_run = first
                doc.positions[child].after_run = out.fragment_count
            if out.fragment_count > first:
                let run: ptr<CssFlowFragment> = &out.fragments[first]
                out.boxes[child].y = run.y
        child = token.next_sibling
    return web_generated_flow(doc, flow, node, WEB_AFTER)

unsafe fn web_inset_pixels(value: i64, basis: i64, math: ptr<WebMathView>) -> i64:
    if value == WEB_INSET_AUTO: return value
    if basis < 0 and web_has_percentage(abs(value)): return WEB_INSET_AUTO
    if web_math_handle(value):
        let pixels: f64 = web_math_resolved(math, value, basis)
        let rounded: i64 = web_snap_pixels(abs(pixels))
        if pixels < 0.0: return 0 - rounded
        return rounded
    let pixels: i64 = web_pixels(abs(value), max(0, basis), math)
    if value < 0: return 0 - pixels
    return pixels

unsafe fn web_clip_rect(style: ptr<BrowserStyle>, box: BrowserRect, math: ptr<WebMathView>) -> BrowserRect:
    let top: i64 = web_inset_pixels(style.clip[0], box.h, math)
    let right: i64 = web_inset_pixels(style.clip[1], box.w, math)
    let bottom: i64 = web_inset_pixels(style.clip[2], box.h, math)
    let left: i64 = web_inset_pixels(style.clip[3], box.w, math)
    if top == WEB_INSET_AUTO: top = 0
    if right == WEB_INSET_AUTO: right = box.w
    if bottom == WEB_INSET_AUTO: bottom = box.h
    if left == WEB_INSET_AUTO: left = 0
    return BrowserRect(box.x + left, box.y + top, max(0, right - left), max(0, bottom - top))

unsafe fn web_overflow_rect(clip: ptr<WebOverflowClip>, x: i64, y: i64) -> BrowserRect:
    let rect: BrowserRect = clip.relative
    rect.x += x
    rect.y += y
    return rect

unsafe fn web_overflow_geometry(doc: ptr<WebLayout>, node: i64, clip: ptr<WebOverflowClip>):
    let box: ptr<CssLayoutBox> = &doc.output.boxes[node]
    let style: ptr<BrowserStyle> = &doc.styles[node]
    let edges: [4]i64
    let scroller: bool = style.display != WEB_TABLE and (style.overflow[0] >= WEB_OVERFLOW_HIDDEN or style.overflow[1] >= WEB_OVERFLOW_HIDDEN)
    if style.display == WEB_TABLE: scroller = style.overflow[0] == WEB_OVERFLOW_HIDDEN or style.overflow[1] == WEB_OVERFLOW_HIDDEN
    let margin: i64 = web_inset_pixels(style.overflow_clip_margin, 0, doc.math)
    let origin: i64 = style.overflow_clip_box
    if scroller and origin == WEB_CLIP_BORDER_BOX:
        origin = 0
        margin = 0
    let inset: i64 = 0
    for side in 0..4:
        let limit: i64 = web_border_edge(style, side)
        edges[side] = limit
        if origin == WEB_CLIP_BORDER_BOX: edges[side] = 0
        elif origin == WEB_CLIP_CONTENT_BOX: edges[side] += web_pixels(style.padding[side], clip.basis, doc.math)
        edges[side] -= margin
        if scroller: edges[side] = max(limit, edges[side])
        if side == 0: inset = edges[side]
        else: inset = max(inset, edges[side])
    let rect: BrowserRect = BrowserRect(edges[3], edges[0], max(0, box.width - edges[3] - edges[1]), max(0, box.height - edges[0] - edges[2]))
    clip.relative = rect
    clip.radius = 0
    if clip.axes != 3 or style.radius == 0: return
    # shortcut: a single inner radius until asymmetric and elliptical corners are supported.
    let radius: i64 = min(min(box.width, box.height) / 2, web_pixels(style.radius, box.width, doc.math))
    if radius == 0: return
    let spread: i64 = 0 - inset
    if spread > radius:
        let ratio: f64 = 1.0 - (radius as f64) / (spread as f64)
        spread = web_snap_pixels((spread as f64) * (1.0 - ratio * ratio * ratio))
    clip.radius = min(min(rect.w, rect.h) / 2, max(0, radius + spread))

unsafe fn web_overflow_owner(clips: ptr<WebOverflowClip>, node: i64, content: bool) -> i64:
    if clips == (0 as ptr<WebOverflowClip>): return 0
    if content and clips[node].axes != 0: return node
    return clips[node].parent

unsafe fn web_overflow_axes(doc: ptr<WebLayout>, node: i64) -> i64:
    let style: ptr<BrowserStyle> = &doc.styles[node]
    let x: i64 = style.overflow[0]
    let y: i64 = style.overflow[1]
    if doc.output.boxes[node].hidden or style.display == WEB_BOXLESS or doc.output.nodes[node].kind != HTML_ELEMENT: return 0
    if web_containment_applies(doc.output, doc.styles, node, WEB_CONTAIN_PAINT): return 3
    if x == 0 and y == 0: return 0
    if style.display == WEB_TABLE_ROW or web_table_group(style.display): return 0
    if style.display == WEB_TABLE:
        # Table roots do not turn auto/scroll into scroll containers.
        if x > WEB_OVERFLOW_HIDDEN: x = 0
        if y > WEB_OVERFLOW_HIDDEN: y = 0
        return (x != 0) as i64 + 2 * ((y != 0) as i64)
    if style.display == WEB_INLINE and not web_out_of_flow(style.position):
        let parent: i64 = web_box_parent(doc.output.nodes, doc.styles, node)
        let display: i64 = doc.styles[parent].display
        if display != WEB_FLEX and display != WEB_GRID: return 0
    # If either axis is scrollable, the other axis's visible/clip becomes auto/hidden.
    if web_overflow_propagates(doc, node): return 0
    if x >= WEB_OVERFLOW_HIDDEN or y >= WEB_OVERFLOW_HIDDEN: return 3
    return (x != 0) as i64 + 2 * ((y != 0) as i64)

unsafe fn web_build_overflow_clips(doc: ptr<WebLayout>):
    let out: ptr<CssLayoutContext> = doc.output
    let links: ptr<WebOverflowClip> = doc.overflow_clips
    if links == (0 as ptr<WebOverflowClip>): return
    for i in 1..out.node_count:
        let parent: i64 = out.nodes[i].parent
        # Out-of-flow boxes escape overflow between them and their containing block.
        if doc.styles[i].display != WEB_BOXLESS and web_out_of_flow(doc.styles[i].position): parent = web_position_container(doc, i, true)
        links[i].parent = web_overflow_owner(links, parent, true)
        links[i].axes = web_overflow_axes(doc, i)
        if links[i].axes > 0: web_overflow_geometry(doc, i, &links[i])

unsafe fn web_intersect_clip(bounds: ptr<BrowserRect>, clip: BrowserRect, axes: i64) -> bool:
    if (axes & 1) != 0:
        let right: i64 = min(bounds.x + bounds.w, clip.x + clip.w)
        bounds.x = max(bounds.x, clip.x)
        bounds.w = right - bounds.x
    if (axes & 2) != 0:
        let bottom: i64 = min(bounds.y + bounds.h, clip.y + clip.h)
        bounds.y = max(bounds.y, clip.y)
        bounds.h = bottom - bounds.y
    return bounds.w > 0 and bounds.h > 0

unsafe fn web_clip_overflow(doc: ptr<WebLayout>, clips: ptr<WebOverflowClip>, node: i64, bounds: BrowserRect, content: bool) -> i64:
    let owner: i64 = doc.styles[node].clip_owner
    while owner > 0:
        let box: ptr<CssLayoutBox> = &doc.output.boxes[owner]
        let clip: BrowserRect = web_clip_rect(&doc.styles[owner], BrowserRect(box.x, box.y, box.width, box.height), doc.math)
        if not web_intersect_clip(&bounds, clip, 3): return 0
        owner = doc.styles[doc.output.nodes[owner].parent].clip_owner
    owner = web_overflow_owner(clips, node, content)
    while owner > 0:
        let box: ptr<CssLayoutBox> = &doc.output.boxes[owner]
        let clip: BrowserRect = web_overflow_rect(&clips[owner], box.x, box.y)
        if not web_intersect_clip(&bounds, clip, clips[owner].axes): return 0
        owner = clips[owner].parent
    return bounds.y + bounds.h

unsafe fn web_relative_axis(start: i64, end: i64, basis: i64, math: ptr<WebMathView>) -> i64:
    let leading: i64 = web_inset_pixels(start, basis, math)
    if leading != WEB_INSET_AUTO: return leading
    let trailing: i64 = web_inset_pixels(end, basis, math)
    if trailing != WEB_INSET_AUTO: return 0 - trailing
    return 0

unsafe fn web_position_container(doc: ptr<WebLayout>, node: i64, positioned: bool) -> i64:
    let ancestor: i64 = doc.output.nodes[node].parent
    let fixed: bool = doc.styles[node].position == WEB_POSITION_FIXED
    while ancestor > 0:
        if positioned:
            let style: ptr<BrowserStyle> = &doc.styles[ancestor]
            if style.display != WEB_BOXLESS and not fixed and style.position != WEB_POSITION_STATIC: return ancestor
            if web_transform_affects_box(style, &doc.output.boxes[ancestor]): return ancestor
            if web_containment_applies(doc.output, doc.styles, ancestor, WEB_CONTAIN_LAYOUT | WEB_CONTAIN_PAINT): return ancestor
        elif doc.positions[ancestor].block: return ancestor
        ancestor = doc.output.nodes[ancestor].parent
    return 0

unsafe fn web_absolute_containing_block(doc: ptr<WebLayout>, node: i64) -> CssLayoutBox:
    let out: ptr<CssLayoutContext> = doc.output
    let parent: i64 = web_position_container(doc, node, true)
    if parent == 0: return CssLayoutBox(0, 0, out.viewport_width, doc.math.height, false)
    let containing: CssLayoutBox = out.boxes[parent]
    let position: ptr<WebPositionLayout> = &doc.positions[parent]
    if position.block:
        let style: ptr<BrowserStyle> = &doc.styles[parent]
        let left: i64 = web_border_edge(style, 3)
        let top: i64 = web_border_edge(style, 0)
        return CssLayoutBox(containing.x + left, containing.y + top, containing.width - left - web_border_edge(style, 1), containing.height - top - web_border_edge(style, 2), false)
    # shortcut: use the first and last laid-out runs until inline box edges are tracked.
    if position.first_run < position.after_run:
        let first: ptr<CssFlowFragment> = &out.fragments[position.first_run]
        let last: ptr<CssFlowFragment> = &out.fragments[position.after_run - 1]
        let width: i64 = max(0, last.x + last.advance - first.x)
        let height: i64 = max(0, last.y + last.line_height - first.y)
        return CssLayoutBox(first.x + position.offset.x, first.y + position.offset.y, width, height, false)
    return containing

unsafe fn web_absolute(doc: ptr<WebLayout>, node: i64, offset: ptr<WebOffset>) -> i64:
    let out: ptr<CssLayoutContext> = doc.output
    let containing: CssLayoutBox = web_absolute_containing_block(doc, node)
    let style: ptr<BrowserStyle> = &doc.styles[node]
    let top: i64 = web_inset_pixels(style.inset[0], containing.height, doc.math)
    let right: i64 = web_inset_pixels(style.inset[1], containing.width, doc.math)
    let bottom: i64 = web_inset_pixels(style.inset[2], containing.height, doc.math)
    let left: i64 = web_inset_pixels(style.inset[3], containing.width, doc.math)
    let area: WebBlock = WebBlock(containing.x, containing.y, containing.width, containing.width, false, WEB_AUTO, containing.height, WebMargin(-1, 0))
    if left != WEB_INSET_AUTO:
        area.x += left
        area.width -= left
    elif right == WEB_INSET_AUTO:
        area.x = out.boxes[node].x + offset.x
        area.width = containing.x + containing.width - area.x
    if right != WEB_INSET_AUTO: area.width -= right
    if top != WEB_INSET_AUTO: area.y += top
    elif bottom == WEB_INSET_AUTO: area.y = out.boxes[node].y + offset.y
    let room_y: i64 = 0
    if top != WEB_INSET_AUTO and bottom != WEB_INSET_AUTO:
        room_y = containing.height - top - bottom - web_margin(style, 0, area.basis, doc.math) - web_margin(style, 2, area.basis, doc.math)
        if style.height == WEB_AUTO and not web_replaced_item(out, node): area.height = max(0, room_y)
    let status: i64 = web_block(doc, node, area, 1, 0 as ptr<i64>)
    if status < 0: return status
    let box: ptr<CssLayoutBox> = &out.boxes[node]
    offset[0] = WebOffset(0, 0)
    if left == WEB_INSET_AUTO and right != WEB_INSET_AUTO:
        offset.x = containing.x + containing.width - right - web_margin(style, 1, area.basis, doc.math) - box.width - box.x
    elif left != WEB_INSET_AUTO and right != WEB_INSET_AUTO and style.margin[3] == WEB_MARGIN_AUTO:
        let free: i64 = area.width - box.width - web_margin(style, 1, area.basis, doc.math)
        offset.x = free
        if style.margin[1] == WEB_MARGIN_AUTO: offset.x = max(0, free) / 2
    if top == WEB_INSET_AUTO and bottom != WEB_INSET_AUTO:
        offset.y = containing.y + containing.height - bottom - web_margin(style, 2, area.basis, doc.math) - box.height - box.y
    elif top != WEB_INSET_AUTO and bottom != WEB_INSET_AUTO and style.margin[0] == WEB_MARGIN_AUTO:
        offset.y = room_y - box.height
        if style.margin[2] == WEB_MARGIN_AUTO: offset.y /= 2
    return 0

unsafe fn web_position_fragments(doc: ptr<WebLayout>) -> i64:
    let out: ptr<CssLayoutContext> = doc.output
    let ordered: bool = true
    let previous: i64 = 0
    let tail_owner: i64 = 0
    let tail_count: i64 = 0
    for i in 0..out.fragment_count:
        let run: ptr<CssFlowFragment> = &out.fragments[i]
        if doc.positions != (0 as ptr<WebPositionLayout>):
            let offset: WebOffset = doc.positions[run.node_index].offset
            run.x += offset.x
            run.y += offset.y
            run.clip_x += offset.x
            run.clip_y += offset.y
        let node: i64 = css_fragment_paint_node(run)
        if node < previous: ordered = false
        if node != previous: tail_owner = 0
        if run.pseudo == WEB_AFTER:
            if tail_owner > 0 and run.node_index > tail_owner: ordered = false
            tail_owner = run.node_index
            tail_count += 1
        elif tail_owner > 0: ordered = false
        previous = node
    if ordered: return 0
    # Stable counting passes order each box's runs before tails, innermost tail first.
    let indices: Buffer<i64>
    let sorted: Buffer<CssFlowFragment>
    defer buffer_free(&indices)
    defer buffer_free(&sorted)
    if buffer_reserve(&indices, out.node_count) < 0 or buffer_reserve(&sorted, out.fragment_count) < 0: return -12
    let slots: ptr<i64> = buffer_data(&indices)
    let runs: ptr<CssFlowFragment> = buffer_data(&sorted)
    for i in 0..out.fragment_count:
        let run: ptr<CssFlowFragment> = &out.fragments[i]
        if run.pseudo == WEB_AFTER: slots[run.node_index] += 1
    let tail: i64 = out.fragment_count - tail_count
    let owner: i64 = out.node_count - 1
    while owner >= 0:
        let count: i64 = slots[owner]
        slots[owner] = tail
        tail += count
        owner -= 1
    let ordinary: i64 = 0
    for i in 0..out.fragment_count:
        let run: ptr<CssFlowFragment> = &out.fragments[i]
        if run.pseudo == WEB_AFTER:
            let origin: i64 = run.node_index
            runs[slots[origin]] = run[0]
            slots[origin] += 1
        else:
            runs[ordinary] = run[0]
            ordinary += 1
    for i in 0..out.node_count: slots[i] = 0
    for i in 0..out.fragment_count: slots[css_fragment_paint_node(&runs[i])] += 1
    let start: i64 = 0
    for i in 0..out.node_count:
        let count: i64 = slots[i]
        slots[i] = start
        start += count
    for i in 0..out.fragment_count:
        let node: i64 = css_fragment_paint_node(&runs[i])
        out.fragments[slots[node]] = runs[i]
        slots[node] += 1
    return 0

unsafe fn web_position_boxes(doc: ptr<WebLayout>) -> i64:
    let out: ptr<CssLayoutContext> = doc.output
    doc.positions[0].content_width = out.viewport_width
    doc.positions[0].content_height = doc.math.height
    for node in 1..out.node_count:
        if node % 64 == 0:
            let remaining: i64 = web_current(doc)
            if remaining < 0: return remaining
        let box: ptr<CssLayoutBox> = &out.boxes[node]
        if box.hidden: continue
        let style: ptr<BrowserStyle> = &doc.styles[node]
        let entry: ptr<WebPositionLayout> = &doc.positions[node]
        let offset: WebOffset = doc.positions[out.nodes[node].parent].offset
        if entry.deferred:
            let status: i64 = web_absolute(doc, node, &offset)
            if status < 0: return status
        elif style.display != WEB_BOXLESS and style.position == WEB_POSITION_RELATIVE:
            let parent: i64 = web_position_container(doc, node, false)
            let width: i64 = doc.positions[parent].content_width
            if entry.block: width = entry.percentage_width
            offset.x += web_relative_axis(style.inset[3], style.inset[1], width, doc.math)
            offset.y += web_relative_axis(style.inset[0], style.inset[2], doc.positions[parent].content_height, doc.math)
        entry.offset = offset
        box.x += offset.x
        box.y += offset.y
    return web_position_fragments(doc)

unsafe fn web_layout_scroll_positions(doc: ptr<WebLayout>, positions: ptr<WebScrollPosition>, flow_bottom: i64):
    let out: ptr<CssLayoutContext> = doc.output
    positions[0] = WebScrollPosition(0, 0, -1, WEB_INSET_AUTO, WEB_INSET_AUTO, 0, 0, 0)
    for node in 1..out.node_count:
        let style: ptr<BrowserStyle> = &doc.styles[node]
        let origin_parent: i64 = out.nodes[node].parent
        let fixed: bool = style.display != WEB_BOXLESS and style.position == WEB_POSITION_FIXED and not out.boxes[node].hidden
        # Only ancestors of the fixed containing block can move its viewport origin.
        if fixed: origin_parent = web_position_container(doc, node, true)
        let fixed_root: i64 = positions[origin_parent].fixed_root
        if fixed and origin_parent == 0: fixed_root = node
        let position: ptr<WebScrollPosition> = &positions[node]
        position[0] = WebScrollPosition(fixed_root, origin_parent, -1, WEB_INSET_AUTO, WEB_INSET_AUTO, 0, 0, 0)
        # shortcut: sticky projects vertical block geometry in the viewport, not inline or nested scroll boxes.
        if out.boxes[node].hidden or not doc.positions[node].block or fixed_root > 0 or style.position != WEB_POSITION_STICKY: continue
        let top: i64 = web_inset_pixels(style.inset[0], doc.math.height, doc.math)
        let bottom: i64 = web_inset_pixels(style.inset[2], doc.math.height, doc.math)
        if top == WEB_INSET_AUTO and bottom == WEB_INSET_AUTO: continue
        let parent: i64 = web_position_container(doc, node, false)
        let start: i64 = 0
        let end: i64 = flow_bottom
        if parent > 0:
            let box: ptr<CssLayoutBox> = &out.boxes[parent]
            let parent_style: ptr<BrowserStyle> = &doc.styles[parent]
            let basis: i64 = doc.positions[parent].percentage_width
            start = box.y + web_border_edge(parent_style, 0) + web_pixels(parent_style.padding[0], basis, doc.math)
            end = box.y + box.height - web_border_edge(parent_style, 2) - web_pixels(parent_style.padding[2], basis, doc.math)
        let width: i64 = doc.positions[node].percentage_width
        start += web_margin(style, 0, width, doc.math)
        end -= out.boxes[node].height + web_margin(style, 2, width, doc.math)
        position[0] = WebScrollPosition(0, origin_parent, parent, top, bottom, start, end, 0)

struct BrowserVisualLayout:
    output: ptr<CssLayoutContext>
    visual: ptr<BrowserVisual>
    styles: ptr<BrowserStyle>
    generated: ptr<WebGenerated>
    attrs: ptr<HtmlAttribute>
    overrides: ptr<CssTextOverrides>
    transfer: ptr<HttpTransfer>
    math: WebMathView
    positioned: bool
    scroll_positions: ptr<Buffer<WebScrollPosition>>
    overflow_clips: ptr<Buffer<WebOverflowClip>>
    cssom_edges: ptr<Buffer<WebBoxEdges>>
    stacked: bool
    transformed: bool

unsafe fn browser_visual_flow(ctx: ptr<BrowserVisualLayout>) -> i64:
    let out: ptr<CssLayoutContext> = ctx.output
    let fontmap: ptr<char> = pango_cairo_font_map_new()
    if fontmap == (0 as ptr<char>): return -12
    defer g_object_unref(fontmap)
    let context: ptr<char> = pango_font_map_create_context(fontmap)
    if context == (0 as ptr<char>): return -12
    defer g_object_unref(context)
    pango_context_set_round_glyph_positions(context, 0)
    let layout: ptr<char> = pango_layout_new(context)
    if layout == (0 as ptr<char>): return -12
    defer g_object_unref(layout)
    let font: ptr<char> = pango_font_description_new()
    if font == (0 as ptr<char>): return -12
    defer pango_font_description_free(font)
    pango_layout_set_single_paragraph_mode(layout, 1)
    let metrics: WebMetrics = WebMetrics(layout, font, 0, 0, 0 as i32, 0 as i32)
    let scratch: ByteBuffer
    defer bytes_free(&scratch)
    let flex_items: Buffer<WebFlexItem>
    defer buffer_free(&flex_items)
    let flex_lines: Buffer<WebFlexLine>
    defer buffer_free(&flex_lines)
    let flex_measures: Buffer<WebFlexMeasure>
    defer buffer_free(&flex_measures)
    let measure_boxes: Buffer<CssLayoutBox>
    defer buffer_free(&measure_boxes)
    let positioning: Buffer<WebPositionLayout>
    defer buffer_free(&positioning)
    let grid_overflow: Buffer<WebGridOverflow>
    defer buffer_free(&grid_overflow)
    ctx.positioned = false
    let scroll_positioned: bool = false
    let largest: i64 = 4096
    let i: i64 = 0
    while i < out.node_count:
        out.boxes[i] = CssLayoutBox(0, 0, 0, 0, false)
        if ctx.styles[i].display != 0 and ctx.styles[i].display != WEB_BOXLESS:
            let position: i64 = ctx.styles[i].position
            if position != WEB_POSITION_STATIC: ctx.positioned = true
            if position == WEB_POSITION_FIXED or position == WEB_POSITION_STICKY: scroll_positioned = true
        largest = max(largest, out.nodes[i].text_length)
        i += 1
    if bytes_reserve(&scratch, largest + 1) < 0: return -12
    let positions: ptr<WebPositionLayout> = 0 as ptr<WebPositionLayout>
    if ctx.positioned:
        if buffer_reserve(&positioning, out.node_count) < 0: return -12
        positions = buffer_data(&positioning)
    let edges: ptr<WebBoxEdges> = 0 as ptr<WebBoxEdges>
    if ctx.cssom_edges != (0 as ptr<Buffer<WebBoxEdges>>):
        if buffer_reserve(ctx.cssom_edges, out.node_count) < 0: return -12
        ctx.cssom_edges.storage.len = out.node_count * sizeof(WebBoxEdges)
        edges = buffer_data(ctx.cssom_edges)
        for node in 0..out.node_count: edges[node].placed = false
    let clips: ptr<WebOverflowClip> = 0 as ptr<WebOverflowClip>
    let doc: WebLayout = WebLayout(out, ctx.styles, ctx.generated, &ctx.visual.images, ctx.attrs, &metrics, scratch.data as ptr<char>, largest + 1, __volt_strlen(out.html_source), ctx.overrides, ctx.transfer, 1, &flex_items, &flex_lines, &flex_measures, &measure_boxes, -1, false, &ctx.math, positions, &grid_overflow, edges, clips)
    ctx.overflow_clips.storage.len = 0
    for node in 1..out.node_count:
        if web_overflow_axes(&doc, node) == 0: continue
        if buffer_reserve(ctx.overflow_clips, out.node_count) < 0: return -12
        ctx.overflow_clips.storage.len = out.node_count * sizeof(WebOverflowClip)
        clips = buffer_data(ctx.overflow_clips)
        clips[0].parent = 0
        clips[0].axes = 0
        for node in 1..out.node_count: clips[node].basis = out.viewport_width
        doc.overflow_clips = clips
        break
    out.fragment_count = 0
    out.text_length = 0
    let flow: WebFlow = WebFlow(0, 0, out.viewport_width, 0, 0, 0, 0, WebMargin(0, 0), 0, false, WEB_AUTO, false, 0, 0, 0, false, false)
    let status: i64 = web_contents(&doc, 0, &flow, 0)
    if status < 0: return status
    web_flush(&doc, &flow)
    if positions != (0 as ptr<WebPositionLayout>):
        status = web_position_boxes(&doc)
        if status < 0: return status
    web_build_overflow_clips(&doc)
    let scrolls: ptr<WebScrollPosition> = 0 as ptr<WebScrollPosition>
    ctx.scroll_positions.storage.len = 0
    if scroll_positioned:
        if buffer_reserve(ctx.scroll_positions, out.node_count) < 0: return -12
        scrolls = buffer_data(ctx.scroll_positions)
        web_layout_scroll_positions(&doc, scrolls, flow.y)
        ctx.scroll_positions.storage.len = out.node_count * sizeof(WebScrollPosition)
    # Overflow extends the scrollable page, not the normal-flow height of its boxes.
    let bottom: i64 = max(0, flow.y)
    ctx.stacked = false
    ctx.transformed = false
    for node in 1..out.node_count:
        let box: ptr<CssLayoutBox> = &out.boxes[node]
        if not box.hidden and ctx.styles[node].display != WEB_BOXLESS:
            if scrolls == (0 as ptr<WebScrollPosition>) or scrolls[node].fixed_root == 0:
                bottom = max(bottom, web_clip_overflow(&doc, clips, node, BrowserRect(box.x, box.y, box.width, box.height), false))
            if out.nodes[node].kind == HTML_ELEMENT:
                if not ctx.stacked and web_starts_context(out, ctx.styles, node): ctx.stacked = true
                if not ctx.transformed and web_transform_affects_box(&ctx.styles[node], box): ctx.transformed = true
    for index in 0..out.fragment_count:
        let run: ptr<CssFlowFragment> = &out.fragments[index]
        if not out.boxes[run.node_index].hidden and (scrolls == (0 as ptr<WebScrollPosition>) or scrolls[run.node_index].fixed_root == 0):
            bottom = max(bottom, web_clip_overflow(&doc, clips, run.node_index, BrowserRect(run.x, run.y, run.advance, run.line_height), true))
    let grid_ends: ptr<WebGridOverflow> = buffer_data(&grid_overflow)
    for i in 0..buffer_len(&grid_overflow):
        let item: WebGridOverflow = grid_ends[i]
        if scrolls == (0 as ptr<WebScrollPosition>) or scrolls[item.node].fixed_root == 0:
            let box: ptr<CssLayoutBox> = &out.boxes[item.node]
            bottom = max(bottom, web_clip_overflow(&doc, clips, item.node, BrowserRect(box.x, box.y, box.width, item.end), true))
    out.boxes[0] = CssLayoutBox(0, 0, out.viewport_width, bottom, false)
    return out.node_count
