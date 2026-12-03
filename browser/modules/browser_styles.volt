use css
use browser_colors
use browser_css_vars
use browser_css_math
use browser_css_animation
use browser_css_transform
use browser_generated
use http

link "-lc"
unsafe extern fn qsort(base: ptr<char>, count: u64, width: u64, compare: fnptr<(ptr<char>, ptr<char>) -> i32>)

const WEB_INLINE: i64 = 1
const WEB_BLOCK: i64 = 2
const WEB_FLEX: i64 = 3
const WEB_GRID: i64 = 4
const WEB_TABLE: i64 = 5
const WEB_TABLE_ROW: i64 = 6
const WEB_FLOW_ROOT: i64 = 7
const WEB_TABLE_ROW_GROUP: i64 = 8
const WEB_TABLE_HEADER_GROUP: i64 = 9
const WEB_TABLE_FOOTER_GROUP: i64 = 10
const WEB_BOXLESS: i64 = 11
const WEB_TABLE_CELL: i64 = 12
const WEB_OVERFLOW_HIDDEN: i64 = 2
const WEB_CONTAIN_SIZE: i64 = 1
const WEB_CONTAIN_LAYOUT: i64 = 2
const WEB_CONTAIN_PAINT: i64 = 4
const WEB_CONTAIN_STYLE: i64 = 8
const WEB_CONTAIN_INLINE_SIZE: i64 = 16
const WEB_AUTO: i64 = -1
const WEB_FIT: i64 = -3
const WEB_CURRENT_COLOR: i64 = -3
const WEB_PERCENT: i64 = 1000000
const WEB_EM: i64 = 2000000
const WEB_REM: i64 = 3000000
const WEB_LINE_RATIO: i64 = 4000000
const WEB_VW: i64 = 5000000
const WEB_VH: i64 = 6000000
const WEB_VMIN: i64 = 7000000
const WEB_VMAX: i64 = 8000000
const WEB_TRACK_SCALE: i64 = 10000000000

const WEB_ALIGN_STRETCH: i64 = 0
const WEB_ALIGN_START: i64 = 1
const WEB_ALIGN_CENTER: i64 = 2
const WEB_ALIGN_END: i64 = 3
const WEB_JUSTIFY_BETWEEN: i64 = 4
const WEB_JUSTIFY_AROUND: i64 = 5
const WEB_JUSTIFY_EVENLY: i64 = 6

const WEB_POSITION_STATIC: i64 = 0
const WEB_POSITION_RELATIVE: i64 = 1
const WEB_POSITION_ABSOLUTE: i64 = 2
const WEB_POSITION_FIXED: i64 = 3
const WEB_POSITION_STICKY: i64 = 4
const WEB_INSET_AUTO: i64 = -10000000
const WEB_MARGIN_AUTO: i64 = WEB_INSET_AUTO
const WEB_Z_AUTO: i64 = -2147483649

fn web_out_of_flow(position: i64) -> bool:
    return position == WEB_POSITION_ABSOLUTE or position == WEB_POSITION_FIXED

fn web_table_group(display: i64) -> bool:
    return display >= WEB_TABLE_ROW_GROUP and display <= WEB_TABLE_FOOTER_GROUP

struct BrowserStyleSheet:
    source: ByteBuffer
    rules: Buffer<CssRule>
    selectors: Buffer<CssSelector>
    declarations: Buffer<CssDeclaration>
    layers: Buffer<CssLayer>
    media: Buffer<CssMediaNode>
    counts: CssParseCounts
    defaults: i64
    block_inline: bool
    viewport_units: bool
    has_rollback: bool
    keyframes: Buffer<WebKeyframes>

struct BrowserStyle:
    color: i64
    background: i64
    display: i64
    margin: [4]i64
    padding: [4]i64
    width: i64
    width_set: bool
    max_width: i64
    min_width: i64
    height: i64
    height_set: bool
    min_height: i64
    max_height: i64
    border_width: [4]i64
    border_style: [4]i64
    border_color: [4]i64
    radius: i64
    font: i64
    family: i64
    weight: i32
    italic: i32
    line_height: i64
    align: i64
    underline: bool
    border_box: bool
    column_gap: i64
    row_gap: i64
    flex_direction: i64
    flex_wrap: i64
    columns: i64
    tracks: [8]i64
    whitespace: i64
    align_items: i64
    align_self: i64
    align_content: i64
    justify: i64
    grow: i64
    shrink: i64
    basis: i64
    gradient: [5]i64
    shadow: [5]i64
    object_fit: i64
    aspect: i64
    position: i64
    inset: [4]i64
    animation: [6]i64
    transition: [8]i64
    transform: WebTransformStyle
    paint_color_inherited: bool
    paint_background_inherited: bool
    paint_color_important: bool
    paint_background_important: bool
    grid_rows: i64
    grid_row_tracks: [8]i64
    grid_auto_row: i64
    z_index: i64
    overflow: [2]i64
    containment: i64
    float_side: i64
    invisible: bool
    clip: [4]i64
    clipped: bool
    clip_owner: i64
    indent: i64
    indent_mode: i64
    overflow_clip_margin: i64
    overflow_clip_box: i64
    opacity: i64
    intrinsic_width: i64
    intrinsic_height: i64

struct WebPseudo:
    style: BrowserStyle
    start: i64
    length: i64

struct WebGenerated:
    slots: Buffer<i64>
    entries: Buffer<WebPseudo>
    text: ByteBuffer

unsafe fn web_pseudo_at(generated: ptr<WebGenerated>, node: i64, kind: i64) -> ptr<WebPseudo>:
    if generated == (0 as ptr<WebGenerated>) or node < 0 or node >= HTML_NODE_LIMIT or kind < WEB_BEFORE or kind > WEB_AFTER: return 0 as ptr<WebPseudo>
    let slot: i64 = node * 2 + kind - 1
    if slot >= buffer_len(&generated.slots): return 0 as ptr<WebPseudo>
    let slots: ptr<i64> = buffer_data(&generated.slots)
    if slots[slot] == 0: return 0 as ptr<WebPseudo>
    return buffer_data(&generated.entries) + slots[slot] - 1

struct WebValue:
    field: i64
    values: [9]i64
    deferred: bool

struct WebWinner:
    rank: i64
    value: i64
    flags: i64

const WEB_WIN_NO_ANIMATION: i64 = 1
const WEB_WIN_NO_HINT: i64 = 2

struct WebCascadeValue:
    value: WebValue
    rank: i64

struct WebContentValue:
    source: string
    declarations: ptr<CssDeclaration>
    text: [4097]char
    length: i64

struct WebSelector:
    specificity: i64
    compound: bool
    length: i64
    pseudo: i64

struct WebPseudoMatch:
    rule: i64
    before: i64
    after: i64

struct WebPending:
    source: string
    declaration: CssDeclaration
    rank: i64
    field: i64

struct WebDeclarations:
    style: ptr<WebWinner>
    vars: ptr<WebVars>
    pending: ptr<Buffer<WebPending>>
    layout: ptr<CssLayoutContext>
    node: i64
    math: ptr<Buffer<WebMathNode>>
    animation_names: ptr<WebAnimationNames>
    candidates: ptr<Buffer<WebCascadeValue>>
    record: bool
    rollback: ptr<WebRollback>

# Margin/padding sides have separate cascade slots for their shorthand and longhands.
const WEB_FIELDS: i64 = 106
const WEB_WIN_ANIMATION: i64 = WEB_FIELDS
const WEB_WIN_TRANSITION: i64 = WEB_WIN_ANIMATION + WEB_ANIMATION_FIELDS
const WEB_WIN_TRANSFORM: i64 = WEB_WIN_TRANSITION + WEB_TRANSITION_FIELDS * 2
const WEB_WIN_CONTENT: i64 = WEB_WIN_TRANSFORM + 3
const WEB_WINNERS: i64 = WEB_WIN_CONTENT + 1
const WEB_POSITION_FIELD: i64 = 61
const WEB_TOP_FIELD: i64 = 62
const WEB_GRID_ROWS_COUNT: i64 = 66
const WEB_GRID_ROWS_FIRST: i64 = 67
const WEB_GRID_AUTO_ROW: i64 = 75
const WEB_Z_INDEX_FIELD: i64 = 76
const WEB_OVERFLOW_X: i64 = 77
const WEB_OVERFLOW_Y: i64 = 78
const WEB_CONTAIN_FIELD: i64 = 79
const WEB_FLOAT_FIELD: i64 = 80
const WEB_VISIBILITY_FIELD: i64 = 81
const WEB_CLIP_FIELD: i64 = 82
const WEB_CLIP_TOP: i64 = WEB_CLIP_FIELD + 1
const WEB_BORDER_WIDTH: i64 = 87
const WEB_BORDER_STYLE: i64 = WEB_BORDER_WIDTH + 4
const WEB_BORDER_COLOR: i64 = WEB_BORDER_STYLE + 4
const WEB_BORDER_SOLID: i64 = 2
const WEB_INDENT_FIELD: i64 = 99
const WEB_INDENT_EACH: i64 = 1
const WEB_INDENT_HANGING: i64 = 2
const WEB_OVERFLOW_CLIP_MARGIN: i64 = 101
const WEB_CLIP_CONTENT_BOX: i64 = 1
const WEB_CLIP_BORDER_BOX: i64 = 2
const WEB_OPACITY_FIELD: i64 = 103
const WEB_OPAQUE: i64 = 1000000
const WEB_INTRINSIC_WIDTH: i64 = 104
const WEB_INTRINSIC_HEIGHT: i64 = 105
const WEB_BORDER_ALL: i64 = 128
const WEB_FONT_ALL: i64 = 129
const WEB_BACKGROUND_ALL: i64 = 130
const WEB_GRADIENT_ALL: i64 = 131
const WEB_SHADOW_ALL: i64 = 132
const WEB_GRID_ALL: i64 = 133
const WEB_GAP_ALL: i64 = 134
const WEB_FLEX_ALL: i64 = 135
const WEB_FLEX_FLOW_ALL: i64 = 136
const WEB_MARGIN_INLINE: i64 = 137
const WEB_MARGIN_BLOCK: i64 = 138
const WEB_PADDING_INLINE: i64 = 139
const WEB_PADDING_BLOCK: i64 = 140
const WEB_PADDING_ALL: i64 = 141
const WEB_MARGIN_ALL: i64 = 142
const WEB_INSET_ALL: i64 = 143
const WEB_GRID_ROWS_ALL: i64 = 144
const WEB_TRANSFORM_PROPERTY: i64 = 160
const WEB_TRANSFORM_ORIGIN_PROPERTY: i64 = 161
const WEB_ALL_PROPERTIES: i64 = 162
const WEB_OVERFLOW_ALL: i64 = 163
const WEB_BORDER_WIDTHS: i64 = 164
const WEB_BORDER_STYLES: i64 = 165
const WEB_BORDER_COLORS: i64 = 166
const WEB_BORDER_SIDE: i64 = 167
const WEB_INTRINSIC_SIZE: i64 = 171
const WEB_CONTENT: i64 = 192
const WEB_CUSTOM_PROPERTY: i64 = -3

unsafe fn web_has_rollback(p: ptr<char>, length: i64) -> bool:
    if length < 6: return false
    let at: i64 = 0
    while at < length:
        let c: char = p[at]
        if c == '\'' or c == '"':
            at += 1
            while at < length and p[at] != c:
                if p[at] == '\\': at += 1
                at += 1
            at += 1
        elif c == '/' and at + 1 < length and p[at + 1] == '*':
            if css_skip_comment(p, &at, length) < 0: return false
        elif css_ident_byte(c):
            let start: i64 = at
            while at < length and css_ident_byte(p[at]): at += 1
            if css_range_equal(p as string, start, at - start, "revert") or css_range_equal(p as string, start, at - start, "revert-layer"): return true
        else: at += 1
    return false

unsafe fn browser_sheet_free(sheet: ptr<BrowserStyleSheet>):
    bytes_free(&sheet.source)
    buffer_free(&sheet.rules)
    buffer_free(&sheet.selectors)
    buffer_free(&sheet.declarations)
    buffer_free(&sheet.layers)
    buffer_free(&sheet.media)
    buffer_free(&sheet.keyframes)

unsafe fn browser_sheet_reset(sheet: ptr<BrowserStyleSheet>) -> i64:
    if bytes_reserve(&sheet.source, CSS_STYLESHEET_LIMIT + 1) < 0: return -12
    if buffer_reserve(&sheet.rules, 1024) < 0 or buffer_reserve(&sheet.selectors, 4096) < 0 or buffer_reserve(&sheet.declarations, 8192) < 0: return -12
    sheet.source.len = 0
    sheet.source.data[0] = 0
    sheet.counts = CssParseCounts(0, 0, 0)
    sheet.layers.storage.len = 0
    sheet.media.storage.len = 0
    sheet.keyframes.storage.len = 0
    sheet.defaults = 0
    sheet.block_inline = false
    sheet.viewport_units = false
    sheet.has_rollback = false
    return 0

unsafe fn web_has_viewport_units(p: ptr<char>, length: i64) -> bool:
    let i: i64 = 1
    while i + 1 < length:
        if p[i - 1] >= '0' and p[i - 1] <= '9' and (p[i] == 'v' or p[i] == 'V'):
            if p[i + 1] == 'w' or p[i + 1] == 'W' or p[i + 1] == 'h' or p[i + 1] == 'H': return true
            if i + 4 <= length and (css_range_equal(p as string, i, 4, "vmin") or css_range_equal(p as string, i, 4, "vmax")): return true
        i += 1
    return false

# Each source has its own parser boundary so a broken sheet cannot swallow the next.
unsafe fn browser_sheet_add(sheet: ptr<BrowserStyleSheet>, bytes: ptr<char>, length: i64, media: i64) -> i64:
    return browser_sheet_add_layer(sheet, bytes, length, media, 0)

unsafe fn browser_sheet_add_layer(sheet: ptr<BrowserStyleSheet>, bytes: ptr<char>, length: i64, media: i64, layer: i64) -> i64:
    let start: i64 = sheet.source.len
    if length < 0 or length > CSS_STYLESHEET_LIMIT - start: return -7
    let target: ptr<char> = sheet.source.data as ptr<char>
    let i: i64 = 0
    while i < length:
        if bytes[i] == '\0':
            target[start] = '\0'
            return -22
        target[start + i] = bytes[i]
        i += 1
    target[start + length] = '\0'
    let counts: CssParseCounts = sheet.counts
    let layer_bytes: i64 = sheet.layers.storage.len
    let media_bytes: i64 = sheet.media.storage.len
    let keyframe_bytes: i64 = sheet.keyframes.storage.len
    let keyframes: Buffer<CssKeyframesRange>
    defer buffer_free(&keyframes)
    let tables: CssBuffers = CssBuffers(buffer_data(&sheet.rules), 1024, buffer_data(&sheet.selectors), 4096, buffer_data(&sheet.declarations), 8192)
    let first: i64 = start
    if length >= 3 and (bytes[0] as i64) == 239 and (bytes[1] as i64) == 187 and (bytes[2] as i64) == 191: first += 3
    let parsed: i64 = css_parse_range(target, first, start + length, &tables, &sheet.counts, true, callback(web_supports_condition), &sheet.layers, media, &keyframes, layer, &sheet.media)
    if parsed >= 0:
        let ranges: ptr<CssKeyframesRange> = buffer_data(&keyframes)
        for k in 0..buffer_len(&keyframes):
            if buffer_len(&sheet.keyframes) == CSS_KEYFRAMES_LIMIT: break
            parsed = web_keyframes_read(target, &ranges[k], &sheet.keyframes)
            if parsed < 0: break
    if parsed < 0:
        target[start] = '\0'
        sheet.counts = counts
        sheet.layers.storage.len = layer_bytes
        sheet.media.storage.len = media_bytes
        sheet.keyframes.storage.len = keyframe_bytes
        return parsed
    sheet.source.len += length
    if not sheet.viewport_units: sheet.viewport_units = web_has_viewport_units(bytes, length)
    if not sheet.has_rollback: sheet.has_rollback = web_has_rollback(bytes, length)
    return 0

unsafe fn web_length(p: ptr<char>, begin: i64, end: i64, math: ptr<Buffer<WebMathNode>>) -> i64:
    if web_math_function(p, begin, end) > 0: return web_math_length(web_math_read(math, p, begin, end))
    let parser: WebMathParser = WebMathParser(p, begin, end, 0, 0, 0, math)
    let value: WebMathValue = web_math_read_number(&parser)
    if value.kind == 0 or value.number < 0.0: return -2
    let at: i64 = parser.at
    if at == end:
        if value.number == 0.0: return 0
        return -2
    let ratio: CssUnitRatio = css_absolute_unit(p as string, at, end - at)
    if ratio.numerator != 0:
        let pixels: f64 = value.number * (ratio.numerator as f64) / (ratio.denominator as f64)
        return web_snap_pixels(pixels)
    # Relative length handles reserve a fixed band for the magnitude.
    if value.number >= 4097.0: return -2
    let hundredths: i64 = (value.number * 100.0 + 0.000000001) as i64
    if css_range_equal(p as string, at, end - at, "%"): return WEB_PERCENT + hundredths
    if css_range_equal(p as string, at, end - at, "em"): return WEB_EM + hundredths
    if css_range_equal(p as string, at, end - at, "rem"): return WEB_REM + hundredths
    if css_range_equal(p as string, at, end - at, "vw"): return WEB_VW + hundredths
    if css_range_equal(p as string, at, end - at, "vh"): return WEB_VH + hundredths
    if css_range_equal(p as string, at, end - at, "vmin"): return WEB_VMIN + hundredths
    if css_range_equal(p as string, at, end - at, "vmax"): return WEB_VMAX + hundredths
    return -2

unsafe fn web_bind_length(length: i64, math: ptr<WebMathView>, font: i64, root: i64) -> i64:
    if web_math_handle(length):
        let bound: i64 = web_math_bind(length, font, root)
        if web_math_percentage(bound): return bound
        return web_math_pixels(math, bound, 0)
    if length >= WEB_VMAX: return min(4096, (length - WEB_VMAX) * max(math.width, math.height) / 10000)
    if length >= WEB_VMIN: return min(4096, (length - WEB_VMIN) * min(math.width, math.height) / 10000)
    if length >= WEB_VH: return min(4096, (length - WEB_VH) * math.height / 10000)
    if length >= WEB_VW: return min(4096, (length - WEB_VW) * math.width / 10000)
    if length >= WEB_REM and length < WEB_LINE_RATIO: return min(4096, (length - WEB_REM) * root / 100)
    if length >= WEB_EM and length < WEB_REM: return min(4096, (length - WEB_EM) * font / 100)
    return length

unsafe fn web_pixels(length: i64, available: i64, math: ptr<WebMathView>) -> i64:
    if length < 0: return length
    if web_math_handle(length): return web_math_pixels(math, length, available)
    if length >= WEB_PERCENT: return min(4096, (length - WEB_PERCENT) * available / 10000)
    return length

unsafe fn web_read_edge(p: ptr<char>, start: i64, end: i64, margin: bool, out: ptr<i64>, math: ptr<Buffer<WebMathNode>>) -> bool:
    if margin: return web_read_inset(p, start, end, out, math)
    out[0] = web_length(p, start, end, math)
    return out[0] >= 0

unsafe fn web_edges(p: ptr<char>, start: i64, end: i64, margin: bool, value: ptr<WebValue>, math: ptr<Buffer<WebMathNode>>) -> bool:
    let n: i64 = 0
    while start < end:
        if n == 4: return false
        let stop: i64 = web_component_scan(p, start, end, true)
        if not web_read_edge(p, start, stop, margin, &value.values[n], math): return false
        n += 1
        start = css_trivia(p, stop, end)
        if start < 0: return false
    if n == 0: return false
    if n == 1: value.values[1] = value.values[0]
    if n < 3: value.values[2] = value.values[0]
    if n < 4: value.values[3] = value.values[1]
    return true

unsafe fn web_logical_pair(p: ptr<char>, start: i64, end: i64, margin: bool, value: ptr<WebValue>, math: ptr<Buffer<WebMathNode>>) -> bool:
    if start == end: return false
    let stop: i64 = web_component_scan(p, start, end, true)
    if not web_read_edge(p, start, stop, margin, &value.values[0], math): return false
    let next: i64 = css_trivia(p, stop, end)
    if next < 0: return false
    value.values[1] = value.values[0]
    if next < end: return web_read_edge(p, next, end, margin, &value.values[1], math)
    return true

unsafe fn web_read_inset(p: ptr<char>, start: i64, end: i64, out: ptr<i64>, math: ptr<Buffer<WebMathNode>>) -> bool:
    if css_range_equal(p as string, start, end - start, "auto"):
        out[0] = WEB_INSET_AUTO
        return true
    let sign: i64 = 1
    if start < end and (p[start] == '-' or p[start] == '+'):
        if p[start] == '-': sign = -1
        start += 1
        if start == end or p[start] == '-' or p[start] == '+' or web_math_function(p, start, end) > 0: return false
    let length: i64 = web_length(p, start, end, math)
    if length < 0: return false
    out[0] = sign * length
    return true

unsafe fn web_inset_shorthand(p: ptr<char>, start: i64, end: i64, value: ptr<WebValue>, math: ptr<Buffer<WebMathNode>>) -> bool:
    let count: i64 = 0
    while start < end:
        if count == 4: return false
        let stop: i64 = web_component_end(p, start, end)
        if not web_read_inset(p, start, stop, &value.values[count], math): return false
        count += 1
        start = css_trim_start(p, stop, end)
    if count == 0: return false
    if count == 1: value.values[1] = value.values[0]
    if count < 3: value.values[2] = value.values[0]
    if count < 4: value.values[3] = value.values[1]
    return true

unsafe fn web_clip_parse(p: ptr<char>, start: i64, end: i64, values: ptr<i64>, math: ptr<Buffer<WebMathNode>>) -> bool:
    let source: string = p as string
    if css_range_equal(source, start, end - start, "auto"):
        values[0] = 0
        for i in 1..5: values[i] = WEB_INSET_AUTO
        return true
    if end - start < 6 or p[end - 1] != ')' or not css_range_equal(source, start, 5, "rect("): return false
    end -= 1
    let at: i64 = css_trivia(p, start + 5, end)
    if at < 0: return false
    let delimiter: i64 = at
    if css_scan_delimiter(p, &delimiter, end, ',', ',', true) < 0: return false
    let commas: bool = delimiter < end
    values[0] = 1
    for i in 1..5:
        let stop: i64 = at
        if commas:
            if css_find_delimiter(p, &stop, end, ',', ',') < 0 or (i < 4 and stop == end) or (i == 4 and stop != end): return false
        else: stop = web_component_scan(p, at, end, true)
        if at >= stop or not web_read_inset(p, at, css_value_end(p, at, stop), &values[i], math): return false
        if values[i] != WEB_INSET_AUTO and web_has_percentage(abs(values[i])): return false
        if commas and stop < end: stop += 1
        at = css_trivia(p, stop, end)
        if at < 0: return false
    return at == end

unsafe fn web_indent_parse(p: ptr<char>, start: i64, end: i64, values: ptr<i64>, math: ptr<Buffer<WebMathNode>>) -> bool:
    let has_length: bool = false
    let mode: i64 = 0
    while start < end:
        let stop: i64 = web_component_scan(p, start, end, true)
        let flag: i64 = 0
        if css_range_equal(p as string, start, stop - start, "each-line"): flag = WEB_INDENT_EACH
        elif css_range_equal(p as string, start, stop - start, "hanging"): flag = WEB_INDENT_HANGING
        if flag != 0:
            if (mode & flag) != 0: return false
            mode |= flag
        else:
            if has_length or not web_read_inset(p, start, stop, &values[0], math) or values[0] == WEB_INSET_AUTO: return false
            has_length = true
        start = css_trivia(p, stop, end)
        if start < 0: return false
    values[1] = mode
    return has_length

unsafe fn web_overflow_clip_margin(p: ptr<char>, start: i64, end: i64, values: ptr<i64>, math: ptr<Buffer<WebMathNode>>) -> bool:
    let has_box: bool = false
    let has_length: bool = false
    while start < end:
        let stop: i64 = web_component_scan(p, start, end, true)
        let box: i64 = -1
        if css_range_equal(p as string, start, stop - start, "padding-box"): box = 0
        elif css_range_equal(p as string, start, stop - start, "content-box"): box = WEB_CLIP_CONTENT_BOX
        elif css_range_equal(p as string, start, stop - start, "border-box"): box = WEB_CLIP_BORDER_BOX
        if box >= 0:
            if has_box: return false
            values[1] = box
            has_box = true
        else:
            if has_length or not web_read_inset(p, start, stop, &values[0], math): return false
            if values[0] == WEB_INSET_AUTO or web_has_percentage(abs(values[0])): return false
            has_length = true
        start = css_trivia(p, stop, end)
        if start < 0: return false
    return has_box or has_length

unsafe fn web_read_opacity(p: ptr<char>, start: i64, end: i64, math: ptr<Buffer<WebMathNode>>) -> i64:
    let number: f64 = 0.0
    if web_math_function(p, start, end) > 0:
        let saved: i64 = math.storage.len
        let value: WebMathValue = web_math_read(math, p, start, end)
        number = value.number
        if value.kind == 3:
            let view: WebMathView = WebMathView(buffer_data(math), buffer_len(math), 0, 0)
            # Do arithmetic in percentage points before dividing once by 100.
            number = web_math_eval(&view, value.node, WebMathBasis(100, 0, 0)) / 100.0
        math.storage.len = saved
        if value.kind != 1 and value.kind != 3: return -2
    else:
        let parser: WebMathParser = WebMathParser(p, start, end, 0, 0, 0, math)
        let value: WebMathValue = web_math_read_number(&parser)
        if value.kind == 0:
            parser.at = start
            value = web_math_read_wide_literal(&parser)
        if value.kind != 1: return -2
        number = value.number
        if parser.at + 1 == end and p[parser.at] == '%': number /= 100.0
        elif parser.at != end: return -2
    if number <= 0.0: return 0
    if number >= 1.0: return WEB_OPAQUE
    # Preserve the stacking context even when the alpha is indistinguishable in pixels.
    return clamp((number * (WEB_OPAQUE as f64) + 0.5) as i64, 1, WEB_OPAQUE - 1)

unsafe fn web_intrinsic_size_value(p: ptr<char>, at: ptr<i64>, end: i64, out: ptr<i64>, math: ptr<Buffer<WebMathNode>>) -> bool:
    let stop: i64 = web_component_scan(p, at[0], end, true)
    if at[0] >= stop: return false
    let value: i64 = 0
    if not css_range_equal(p as string, at[0], stop - at[0], "none"):
        value = web_length(p, at[0], stop, math)
        if value < 0 or web_has_percentage(value): return false
    let next: i64 = css_trivia(p, stop, end)
    if next < 0: return false
    at[0] = next
    out[0] = value
    return true

fn web_has_percentage(length: i64) -> bool:
    if web_math_handle(length): return web_math_percentage(length)
    return length >= WEB_PERCENT and length < WEB_EM

unsafe fn web_border_component(p: ptr<char>, start: i64, end: i64, kind: i64, math: ptr<Buffer<WebMathNode>>) -> i64:
    let source: string = p as string
    let n: i64 = end - start
    if kind == 0:
        if css_range_equal(source, start, n, "thin"): return 1
        if css_range_equal(source, start, n, "medium"): return 3
        if css_range_equal(source, start, n, "thick"): return 5
        let width: i64 = web_length(p, start, end, math)
        if web_has_percentage(width): return -2
        return width
    if kind == 1:
        if css_range_equal(source, start, n, "none"): return 0
        if css_range_equal(source, start, n, "hidden"): return 1
        if css_range_equal(source, start, n, "solid"): return WEB_BORDER_SOLID
        return -2
    if css_range_equal(source, start, n, "currentcolor"): return WEB_CURRENT_COLOR
    return web_color_part(p, start, end)

unsafe fn web_border(p: ptr<char>, start: i64, end: i64, values: ptr<i64>, math: ptr<Buffer<WebMathNode>>) -> bool:
    values[0] = 3
    values[1] = 0
    values[2] = WEB_CURRENT_COLOR
    let seen: i64 = 0
    while start < end:
        let stop: i64 = web_component_scan(p, start, end, true)
        let kind: i64 = 0
        let part: i64 = web_border_component(p, start, stop, kind, math)
        while part == -2 and kind < 2:
            kind += 1
            part = web_border_component(p, start, stop, kind, math)
        let bit: i64 = 1 << kind
        if part == -2 or (seen & bit) != 0: return false
        values[kind] = part
        seen |= bit
        start = css_trivia(p, stop, end)
        if start < 0: return false
    return seen != 0

unsafe fn web_border_sides(p: ptr<char>, start: i64, end: i64, kind: i64, values: ptr<i64>, math: ptr<Buffer<WebMathNode>>) -> bool:
    let count: i64 = 0
    while start < end:
        if count == 4: return false
        let stop: i64 = web_component_scan(p, start, end, true)
        let part: i64 = web_border_component(p, start, stop, kind, math)
        if part == -2: return false
        values[count] = part
        count += 1
        start = css_trivia(p, stop, end)
        if start < 0: return false
    if count == 0: return false
    if count < 2: values[1] = values[0]
    if count < 3: values[2] = values[0]
    if count < 4: values[3] = values[1]
    return true

unsafe fn web_border_field(source: string, decl: ptr<CssDeclaration>) -> i64:
    if css_property_equal(source, decl, "border"): return WEB_BORDER_ALL
    if css_property_equal(source, decl, "border-radius"): return 18
    if css_property_equal(source, decl, "border-width"): return WEB_BORDER_WIDTHS
    if css_property_equal(source, decl, "border-style"): return WEB_BORDER_STYLES
    if css_property_equal(source, decl, "border-color"): return WEB_BORDER_COLORS
    let sides: [4]string = ["border-top", "border-right", "border-bottom", "border-left"]
    for side in 0..4:
        let start: i64 = decl.property_start
        let length: i64 = __volt_strlen(sides[side])
        if decl.property_length < length or not css_range_equal(source, start, length, sides[side]): continue
        if decl.property_length == length: return WEB_BORDER_SIDE + side
        start += length
        let n: i64 = decl.property_length - length
        if css_range_equal(source, start, n, "-width"): return WEB_BORDER_WIDTH + side
        if css_range_equal(source, start, n, "-style"): return WEB_BORDER_STYLE + side
        if css_range_equal(source, start, n, "-color"): return WEB_BORDER_COLOR + side
    return -1

unsafe fn web_border_edge(style: ptr<BrowserStyle>, side: i64) -> i64:
    if style.border_style[side] != WEB_BORDER_SOLID: return 0
    return style.border_width[side]

unsafe fn web_track(p: ptr<char>, start: i64, end: i64, math: ptr<Buffer<WebMathNode>>) -> i64:
    if end - start > 2 and css_range_equal(p as string, end - 2, 2, "fr"):
        let i: i64 = start
        let weight: i64 = web_decimal(p, &i, end - 2)
        if i == end - 2 and weight > 0 and weight <= 6400: return weight * WEB_TRACK_SCALE
        return -2
    if end - start > 10 and p[end - 1] == ')' and css_range_equal(p as string, start, 7, "minmax("):
        let i: i64 = css_trim_start(p, start + 7, end - 1)
        let comma: i64 = i
        if css_find_delimiter(p, &comma, end - 1, ',', ',') < 0 or comma == end - 1: return -2
        let size: i64 = web_length(p, i, css_trim_end(p, i, comma), math)
        i = css_trim_start(p, comma + 1, end - 1)
        let right: i64 = css_trim_end(p, i, end - 1)
        if size < 0 or right - i <= 2 or not css_range_equal(p as string, right - 2, 2, "fr"): return -2
        let weight: i64 = web_decimal(p, &i, right - 2)
        if i != right - 2 or weight <= 0 or weight > 6400: return -2
        return weight * WEB_TRACK_SCALE + size
    return web_length(p, start, end, math)

unsafe fn web_grid_track(p: ptr<char>, start: i64, end: i64, rows: bool, math: ptr<Buffer<WebMathNode>>) -> i64:
    if not rows: return web_track(p, start, end, math)
    # shortcut: intrinsic and fractional row tracks need content measurement before distribution.
    if css_range_equal(p as string, start, end - start, "auto"): return WEB_AUTO
    return web_length(p, start, end, math)

unsafe fn web_grid_tracks(p: ptr<char>, start: i64, end: i64, value: ptr<WebValue>, math: ptr<Buffer<WebMathNode>>) -> bool:
    let i: i64 = css_trivia(p, start, end)
    if i < 0: return false
    let rows: bool = value.field == WEB_GRID_ROWS_ALL
    if css_range_equal(p as string, start, end - start, "none"):
        if not rows:
            value.values[0] = 1
            value.values[1] = 100 * WEB_TRACK_SCALE
        return true
    let count: i64 = 0
    while i < end:
        let stop: i64 = web_component_scan(p, i, end, true)
        let first: i64 = count
        let repeats: i64 = 1
        let left: i64 = i
        let right: i64 = stop
        if stop - i >= 9 and css_range_equal(p as string, i, 7, "repeat(") and p[stop - 1] == ')':
            right -= 1
            let number: i64 = css_trivia(p, i + 7, right)
            if number < 0: return false
            let comma: i64 = number
            if css_find_delimiter(p, &comma, right, ',', ',') < 0 or comma == right: return false
            left = css_trivia(p, comma + 1, right)
            if left < 0: return false
            right = css_value_end(p, left, right)
            let number_end: i64 = css_value_end(p, number, comma)
            let at: i64 = number
            if at < number_end and p[at] == '+': at += 1
            repeats = 0
            while at < number_end and p[at] >= '0' and p[at] <= '9':
                repeats = repeats * 10 + (p[at] as i64 - 48)
                if repeats > 8: return false
                at += 1
            if at != number_end or repeats < 1:
                # shortcut: auto repetition is one column pattern; mixed auto lists need track placement.
                if rows or i != start or stop != end: return false
                let mode: i64 = 0
                if css_range_equal(p as string, number, number_end - number, "auto-fit"): mode = -1
                elif css_range_equal(p as string, number, number_end - number, "auto-fill"): mode = -2
                if mode == 0: return false
                let track: i64 = web_track(p, left, right, math)
                if track <= 0 or track % WEB_TRACK_SCALE <= 0: return false
                value.values[0] = mode
                value.values[1] = track
                return true
        while left < right:
            if count == 8: return false
            let next: i64 = web_component_scan(p, left, right, true)
            let track: i64 = web_grid_track(p, left, next, rows, math)
            if track < WEB_AUTO: return false
            count += 1
            value.values[count] = track
            left = css_trivia(p, next, right)
            if left < 0: return false
        let length: i64 = count - first
        if length == 0 or first + length * repeats > 8: return false
        for n in 0..length * (repeats - 1):
            value.values[count + 1] = value.values[first + n % length + 1]
            count += 1
        i = css_trivia(p, stop, end)
        if i < 0: return false
    value.values[0] = count
    return count > 0

unsafe fn web_font_size(p: ptr<char>, start: i64, end: i64, math: ptr<Buffer<WebMathNode>>) -> i64:
    let source: string = p as string
    if css_range_equal(source, start, end - start, "small"): return 13
    if css_range_equal(source, start, end - start, "medium"): return 16
    if css_range_equal(source, start, end - start, "large"): return 18
    return web_length(p, start, end, math)

unsafe fn web_font_family(p: ptr<char>, start: i64, end: i64) -> i64:
    let source: string = p as string
    let i: i64 = start
    while i < end:
        let comma: i64 = i
        if css_find_delimiter(p, &comma, end, ',', ',') < 0: return -2
        let left: i64 = css_trim_start(p, i, comma)
        let right: i64 = css_trim_end(p, left, comma)
        if left == right: return -2
        if right - left >= 2 and (p[left] == '\'' or p[left] == '"') and p[left] == p[right - 1]:
            left += 1
            right -= 1
        let n: i64 = right - left
        if css_range_equal(source, left, n, "monospace") or css_range_equal(source, left, n, "Courier New"): return 2
        if css_range_equal(source, left, n, "serif") or css_range_equal(source, left, n, "Times New Roman"): return 0
        if css_range_equal(source, left, n, "sans-serif") or css_range_equal(source, left, n, "Arial"): return 1
        if css_range_equal(source, left, n, "system-ui"): return 3
        i = comma + 1
    if start == end: return -2
    return 0

unsafe fn web_font_weight(p: ptr<char>, start: i64, end: i64) -> i64:
    if css_range_equal(p as string, start, end - start, "normal"): return 400
    if css_range_equal(p as string, start, end - start, "bold") or css_range_equal(p as string, start, end - start, "bolder"): return 700
    if end - start == 3 and p[start] >= '1' and p[start] <= '9' and p[start + 1] == '0' and p[start + 2] == '0': return (p[start] as i64 - 48) * 100
    return -2

unsafe fn web_line_height(p: ptr<char>, start: i64, end: i64, math: ptr<Buffer<WebMathNode>>) -> i64:
    if css_range_equal(p as string, start, end - start, "normal"): return WEB_AUTO
    if web_math_function(p, start, end) > 0:
        let value: WebMathValue = web_math_read(math, p, start, end)
        if value.kind == 1: return WEB_LINE_RATIO + (max(0.0, min(256.0, value.number)) * 100.0 + 0.5) as i64
        return web_math_length(value)
    let length: i64 = web_length(p, start, end, math)
    if length >= 0: return length
    let i: i64 = start
    let scale: i64 = 100
    let factor: i64 = 0
    let dot: bool = false
    while i < end:
        if p[i] == '.' and not dot: dot = true
        elif p[i] >= '0' and p[i] <= '9':
            if dot:
                scale /= 10
                factor += (p[i] as i64 - 48) * scale
            else:
                factor = factor * 10 + (p[i] as i64 - 48) * 100
                if factor > 1000: return -2
        else: return -2
        i += 1
    if factor > 0: return WEB_LINE_RATIO + factor
    return -2

unsafe fn web_font_part_end(p: ptr<char>, at: i64, end: i64) -> i64:
    let stop: i64 = web_component_end(p, at, end)
    let slash: i64 = at
    if css_find_delimiter(p, &slash, stop, '/', '/') < 0: return at
    return slash

unsafe fn web_font_shorthand(p: ptr<char>, start: i64, end: i64, value: ptr<WebValue>, math: ptr<Buffer<WebMathNode>>) -> bool:
    let i: i64 = start
    let size: i64 = -2
    let weight: i64 = 400
    let italic: i64 = 0
    let line: i64 = WEB_AUTO
    let weight_seen: bool = false
    let position_seen: bool = false
    while i < end:
        let stop: i64 = web_font_part_end(p, i, end)
        if stop == i: return false
        size = web_font_size(p, i, stop, math)
        if size >= 0:
            i = css_trim_start(p, stop, end)
            break
        if css_range_equal(p as string, i, stop - i, "italic") or css_range_equal(p as string, i, stop - i, "oblique"):
            if position_seen: return false
            position_seen = true
            italic = 2
            if css_range_equal(p as string, i, stop - i, "oblique"): italic = 1
        elif not css_range_equal(p as string, i, stop - i, "normal"):
            if weight_seen: return false
            weight = web_font_weight(p, i, stop)
            if weight < 0: return false
            weight_seen = true
        i = css_trim_start(p, stop, end)
    if size < 0 or i == end: return false
    if p[i] == '/':
        i = css_trim_start(p, i + 1, end)
        let stop: i64 = web_component_end(p, i, end)
        line = web_line_height(p, i, stop, math)
        if line == -2: return false
        i = css_trim_start(p, stop, end)
    let family: i64 = web_font_family(p, i, end)
    if family < 0: return false
    value.field = WEB_FONT_ALL
    value.values[0] = size
    value.values[1] = family
    value.values[2] = weight
    value.values[3] = italic
    value.values[4] = line
    return true

unsafe fn web_background(source: string, decl: ptr<CssDeclaration>, value: ptr<WebValue>, kind: i64) -> bool:
    let p: ptr<char> = source as ptr<char>
    let start: i64 = decl.value_start
    let end: i64 = start + decl.value_length
    if kind != 1:
        if web_gradient(p, start, end, &value.values[0]):
            value.field = WEB_GRADIENT_ALL
            if kind == 0:
                value.field = WEB_BACKGROUND_ALL
                value.values[5] = -1
            return true
        if css_value_equal(source, decl, "none"):
            value.field = WEB_GRADIENT_ALL
            if kind == 0:
                value.field = WEB_BACKGROUND_ALL
                value.values[5] = -1
            return true
        if kind == 2: return false
        let stop: i64 = web_component_end(p, start, end)
        let next: i64 = css_trim_start(p, stop, end)
        if next < end:
            let color: i64 = -2
            if web_gradient(p, start, stop, &value.values[0]): color = web_color_part(p, next, end)
            elif web_gradient(p, next, end, &value.values[0]): color = web_color_part(p, start, stop)
            if color != -2:
                value.field = WEB_BACKGROUND_ALL
                value.values[5] = color
                return true
    let color: i64 = web_color(source, decl)
    if color == -2: return false
    value.field = 1
    if kind == 0:
        value.field = WEB_BACKGROUND_ALL
        value.values[5] = color
    else: value.values[0] = color
    return true

unsafe fn web_signed_pixels(p: ptr<char>, start: i64, end: i64) -> i64:
    let i: i64 = start
    let number: i64 = web_decimal(p, &i, end)
    if number == WEB_BAD_NUMBER or number < -25600 or number > 25600: return WEB_BAD_NUMBER
    if not (number == 0 and i == end) and not css_range_equal(p as string, i, end - i, "px"): return WEB_BAD_NUMBER
    if number < 0: return 0 - ((0 - number + 50) / 100)
    return (number + 50) / 100

unsafe fn web_shadow(source: string, decl: ptr<CssDeclaration>, value: ptr<WebValue>) -> bool:
    value.field = WEB_SHADOW_ALL
    if css_value_equal(source, decl, "none"): return true
    let p: ptr<char> = source as ptr<char>
    let i: i64 = decl.value_start
    let end: i64 = i + decl.value_length
    let count: i64 = 0
    let color_seen: bool = false
    let ink: i64 = WEB_CURRENT_COLOR
    while i < end:
        let stop: i64 = web_component_end(p, i, end)
        let length: i64 = web_signed_pixels(p, i, stop)
        if length == WEB_BAD_NUMBER:
            if color_seen: return false
            if css_range_equal(source, i, stop - i, "currentcolor"): ink = WEB_CURRENT_COLOR
            else: ink = web_color_part(p, i, stop)
            if ink == -2: return false
            color_seen = true
        else:
            if count == 4 or (count == 2 and length < 0): return false
            value.values[count + 1] = length
            count += 1
        i = css_trim_start(p, stop, end)
    if count < 2: return false
    if ink == WEB_CURRENT_COLOR: value.values[0] = -1
    elif ink >= 0: value.values[0] = ink + 1
    return true

unsafe fn web_box_align(source: string, decl: ptr<CssDeclaration>, justify: bool) -> i64:
    if css_value_equal(source, decl, "center"): return WEB_ALIGN_CENTER
    if css_value_equal(source, decl, "flex-end") or css_value_equal(source, decl, "end"): return WEB_ALIGN_END
    if css_value_equal(source, decl, "flex-start") or css_value_equal(source, decl, "start"): return WEB_ALIGN_START
    if css_value_equal(source, decl, "normal") or css_value_equal(source, decl, "stretch"): return WEB_ALIGN_STRETCH
    if justify:
        if css_value_equal(source, decl, "space-between"): return WEB_JUSTIFY_BETWEEN
        if css_value_equal(source, decl, "space-around"): return WEB_JUSTIFY_AROUND
        if css_value_equal(source, decl, "space-evenly"): return WEB_JUSTIFY_EVENLY
    return -2

unsafe fn web_flex_factor(p: ptr<char>, i: i64, stop: i64) -> i64:
    let at: i64 = i
    let weight: i64 = web_decimal(p, &at, stop)
    if at != stop or weight < 0 or weight > 6400: return -2
    return weight

unsafe fn web_flex_basis(p: ptr<char>, i: i64, stop: i64, math: ptr<Buffer<WebMathNode>>) -> i64:
    if css_range_equal(p as string, i, stop - i, "auto"): return WEB_AUTO
    return web_length(p, i, stop, math)

unsafe fn web_flex_direction(source: string, start: i64, size: i64) -> i64:
    if css_range_equal(source, start, size, "row"): return 0
    if css_range_equal(source, start, size, "column"): return 1
    if css_range_equal(source, start, size, "row-reverse"): return 2
    if css_range_equal(source, start, size, "column-reverse"): return 3
    return -2

unsafe fn web_flex_wrap(source: string, start: i64, size: i64) -> i64:
    if css_range_equal(source, start, size, "nowrap"): return 0
    if css_range_equal(source, start, size, "wrap"): return 1
    if css_range_equal(source, start, size, "wrap-reverse"): return 2
    return -2

unsafe fn web_flex_flow(source: string, start: i64, end: i64, value: ptr<WebValue>) -> bool:
    value.field = WEB_FLEX_FLOW_ALL
    let direction: i64 = -2
    let wrap: i64 = -2
    while start < end:
        let stop: i64 = web_component_end(source as ptr<char>, start, end)
        let axis: i64 = web_flex_direction(source, start, stop - start)
        if axis >= 0 and direction < 0: direction = axis
        else:
            let mode: i64 = web_flex_wrap(source, start, stop - start)
            if mode < 0 or wrap >= 0: return false
            wrap = mode
        start = css_trim_start(source as ptr<char>, stop, end)
    if direction < 0 and wrap < 0: return false
    value.values[0] = max(0, direction)
    value.values[1] = max(0, wrap)
    return true

unsafe fn web_flex(p: ptr<char>, start: i64, end: i64, value: ptr<WebValue>, math: ptr<Buffer<WebMathNode>>) -> bool:
    value.field = WEB_FLEX_ALL
    let source: string = p as string
    value.values[0] = 100
    value.values[1] = 100
    value.values[2] = WEB_AUTO
    if css_range_equal(source, start, end - start, "auto"): return true
    if css_range_equal(source, start, end - start, "none"):
        value.values[0] = 0
        value.values[1] = 0
        return true
    if css_range_equal(source, start, end - start, "initial"):
        value.values[0] = 0
        return true
    let stop: i64 = web_component_end(p, start, end)
    let grow: i64 = web_flex_factor(p, start, stop)
    let i: i64 = css_trim_start(p, stop, end)
    if grow < 0:
        if i != end: return false
        value.values[2] = web_flex_basis(p, start, stop, math)
        return value.values[2] >= WEB_AUTO
    value.values[0] = grow
    value.values[2] = WEB_PERCENT  # The omitted basis is 0%; it is auto on an indefinite main axis.
    if i == end: return true
    stop = web_component_end(p, i, end)
    let shrink: i64 = web_flex_factor(p, i, stop)
    if shrink < 0:
        value.values[2] = web_flex_basis(p, i, stop, math)
        return value.values[2] >= WEB_AUTO and css_trim_start(p, stop, end) == end
    value.values[1] = shrink
    i = css_trim_start(p, stop, end)
    if i == end: return true
    value.values[2] = web_flex_basis(p, i, end, math)
    return value.values[2] >= WEB_AUTO

unsafe fn web_aspect(p: ptr<char>, start: i64, end: i64) -> i64:
    if css_range_equal(p as string, start, end - start, "auto"): return 0
    let i: i64 = start
    let first: i64 = web_decimal(p, &i, end)
    if first <= 0: return -2
    i = css_trim_start(p, i, end)
    let second: i64 = 100
    if i < end and p[i] == '/':
        i = css_trim_start(p, i + 1, end)
        second = web_decimal(p, &i, end)
        i = css_trim_start(p, i, end)
    if i != end or second <= 0: return -2
    let ratio: i64 = (first * 10000 + second / 2) / second
    if ratio < 100 or ratio > 1000000: return -2
    return ratio

unsafe fn web_read_z_index(source: string, decl: ptr<CssDeclaration>, value: ptr<i64>) -> bool:
    if css_value_equal(source, decl, "auto"):
        value[0] = WEB_Z_AUTO
        return true
    let p: ptr<char> = source as ptr<char>
    let at: i64 = decl.value_start
    let end: i64 = at + decl.value_length
    if at == end: return false
    let negative: bool = p[at] == '-'
    if negative or p[at] == '+': at += 1
    if at == end: return false
    let limit: i64 = 2147483647
    if negative: limit += 1
    let number: i64 = 0
    while at < end:
        if p[at] < '0' or p[at] > '9': return false
        number = min(limit, number * 10 + (p[at] as i64 - 48))
        at += 1
    if negative: number = 0 - number
    value[0] = number
    return true

unsafe fn web_property_field(source: string, decl: ptr<CssDeclaration>) -> i64:
    if css_property_equal(source, decl, "content"): return WEB_CONTENT
    if css_property_equal(source, decl, "color"): return 0
    if css_property_equal(source, decl, "background"): return WEB_BACKGROUND_ALL
    if css_property_equal(source, decl, "background-color"): return 1
    if css_property_equal(source, decl, "background-image"): return WEB_GRADIENT_ALL
    if css_property_equal(source, decl, "box-shadow"): return WEB_SHADOW_ALL
    if css_property_equal(source, decl, "display"): return 2
    if css_property_equal(source, decl, "margin"): return WEB_MARGIN_ALL
    if css_property_equal(source, decl, "padding"): return WEB_PADDING_ALL
    if css_property_equal(source, decl, "margin-inline"): return WEB_MARGIN_INLINE
    if css_property_equal(source, decl, "margin-block"): return WEB_MARGIN_BLOCK
    if css_property_equal(source, decl, "padding-inline"): return WEB_PADDING_INLINE
    if css_property_equal(source, decl, "padding-block"): return WEB_PADDING_BLOCK
    # The layout currently has one writing mode: horizontal, left to right.
    if css_property_equal(source, decl, "margin-top") or css_property_equal(source, decl, "margin-block-start"): return 3
    if css_property_equal(source, decl, "margin-right") or css_property_equal(source, decl, "margin-inline-end"): return 4
    if css_property_equal(source, decl, "margin-bottom") or css_property_equal(source, decl, "margin-block-end"): return 5
    if css_property_equal(source, decl, "margin-left") or css_property_equal(source, decl, "margin-inline-start"): return 6
    if css_property_equal(source, decl, "padding-top") or css_property_equal(source, decl, "padding-block-start"): return 7
    if css_property_equal(source, decl, "padding-right") or css_property_equal(source, decl, "padding-inline-end"): return 8
    if css_property_equal(source, decl, "padding-bottom") or css_property_equal(source, decl, "padding-block-end"): return 9
    if css_property_equal(source, decl, "padding-left") or css_property_equal(source, decl, "padding-inline-start"): return 10
    if css_property_equal(source, decl, "width") or css_property_equal(source, decl, "inline-size"): return 11
    if css_property_equal(source, decl, "max-width") or css_property_equal(source, decl, "max-inline-size"): return 12
    if css_property_equal(source, decl, "min-width") or css_property_equal(source, decl, "min-inline-size"): return 13
    if css_property_equal(source, decl, "height") or css_property_equal(source, decl, "block-size"): return 14
    if css_property_equal(source, decl, "min-height") or css_property_equal(source, decl, "min-block-size"): return 15
    if css_property_equal(source, decl, "max-height") or css_property_equal(source, decl, "max-block-size"): return 60
    if decl.property_length >= 6 and css_range_equal(source, decl.property_start, 6, "border"): return web_border_field(source, decl)
    if css_property_equal(source, decl, "font"): return WEB_FONT_ALL
    if css_property_equal(source, decl, "font-size"): return 19
    if css_property_equal(source, decl, "font-family"): return 20
    if css_property_equal(source, decl, "font-weight"): return 21
    if css_property_equal(source, decl, "font-style"): return 22
    if css_property_equal(source, decl, "line-height"): return 23
    if css_property_equal(source, decl, "text-align"): return 24
    if css_property_equal(source, decl, "text-decoration") or css_property_equal(source, decl, "text-decoration-line"): return 25
    if css_property_equal(source, decl, "box-sizing"): return 26
    if css_property_equal(source, decl, "gap"): return WEB_GAP_ALL
    if css_property_equal(source, decl, "column-gap"): return 27
    if css_property_equal(source, decl, "row-gap"): return 32
    if css_property_equal(source, decl, "flex-flow"): return WEB_FLEX_FLOW_ALL
    if css_property_equal(source, decl, "flex-direction"): return 28
    if css_property_equal(source, decl, "flex-wrap"): return 29
    if css_property_equal(source, decl, "grid-template-columns"): return WEB_GRID_ALL
    if css_property_equal(source, decl, "grid-template-rows"): return WEB_GRID_ROWS_ALL
    if css_property_equal(source, decl, "grid-auto-rows"): return WEB_GRID_AUTO_ROW
    if css_property_equal(source, decl, "white-space"): return 31
    if css_property_equal(source, decl, "align-items"): return 33
    if css_property_equal(source, decl, "align-self"): return 34
    if css_property_equal(source, decl, "justify-content"): return 35
    if css_property_equal(source, decl, "align-content"): return 59
    if css_property_equal(source, decl, "flex"): return WEB_FLEX_ALL
    if css_property_equal(source, decl, "flex-grow"): return 36
    if css_property_equal(source, decl, "flex-shrink"): return 37
    if css_property_equal(source, decl, "flex-basis"): return 38
    if css_property_equal(source, decl, "object-fit"): return 57
    if css_property_equal(source, decl, "aspect-ratio"): return 58
    if css_property_equal(source, decl, "position"): return WEB_POSITION_FIELD
    if css_property_equal(source, decl, "inset"): return WEB_INSET_ALL
    if css_property_equal(source, decl, "top"): return WEB_TOP_FIELD
    if css_property_equal(source, decl, "right"): return WEB_TOP_FIELD + 1
    if css_property_equal(source, decl, "bottom"): return WEB_TOP_FIELD + 2
    if css_property_equal(source, decl, "left"): return WEB_TOP_FIELD + 3
    if css_property_equal(source, decl, "z-index"): return WEB_Z_INDEX_FIELD
    if css_property_equal(source, decl, "transform"): return WEB_TRANSFORM_PROPERTY
    if css_property_equal(source, decl, "transform-origin"): return WEB_TRANSFORM_ORIGIN_PROPERTY
    if css_property_equal(source, decl, "animation"): return WEB_ANIMATION_ALL
    if css_property_equal(source, decl, "animation-name"): return WEB_ANIMATION_BASE + WEB_ANIMATION_NAME
    if css_property_equal(source, decl, "animation-duration"): return WEB_ANIMATION_BASE + WEB_ANIMATION_DURATION
    if css_property_equal(source, decl, "animation-delay"): return WEB_ANIMATION_BASE + WEB_ANIMATION_DELAY
    if css_property_equal(source, decl, "animation-iteration-count"): return WEB_ANIMATION_BASE + WEB_ANIMATION_ITERATIONS
    if css_property_equal(source, decl, "animation-fill-mode"): return WEB_ANIMATION_BASE + WEB_ANIMATION_FILL
    if css_property_equal(source, decl, "animation-timing-function"): return WEB_ANIMATION_BASE + WEB_ANIMATION_TIMING
    if css_property_equal(source, decl, "transition"): return WEB_TRANSITION_ALL
    if css_property_equal(source, decl, "transition-property"): return WEB_TRANSITION_BASE + WEB_TRANSITION_PROPERTY
    if css_property_equal(source, decl, "transition-duration"): return WEB_TRANSITION_BASE + WEB_TRANSITION_DURATION
    if css_property_equal(source, decl, "transition-delay"): return WEB_TRANSITION_BASE + WEB_TRANSITION_DELAY
    if css_property_equal(source, decl, "transition-timing-function"): return WEB_TRANSITION_BASE + WEB_TRANSITION_TIMING
    if css_property_equal(source, decl, "all"): return WEB_ALL_PROPERTIES
    if css_property_equal(source, decl, "overflow"): return WEB_OVERFLOW_ALL
    if css_property_equal(source, decl, "overflow-x"): return WEB_OVERFLOW_X
    if css_property_equal(source, decl, "overflow-y"): return WEB_OVERFLOW_Y
    if css_property_equal(source, decl, "contain"): return WEB_CONTAIN_FIELD
    if css_property_equal(source, decl, "float"): return WEB_FLOAT_FIELD
    if css_property_equal(source, decl, "visibility"): return WEB_VISIBILITY_FIELD
    if css_property_equal(source, decl, "clip"): return WEB_CLIP_FIELD
    if css_property_equal(source, decl, "text-indent"): return WEB_INDENT_FIELD
    if css_property_equal(source, decl, "overflow-clip-margin"): return WEB_OVERFLOW_CLIP_MARGIN
    if css_property_equal(source, decl, "opacity"): return WEB_OPACITY_FIELD
    if css_property_equal(source, decl, "contain-intrinsic-size"): return WEB_INTRINSIC_SIZE
    if css_property_equal(source, decl, "contain-intrinsic-width") or css_property_equal(source, decl, "contain-intrinsic-inline-size"): return WEB_INTRINSIC_WIDTH
    if css_property_equal(source, decl, "contain-intrinsic-height") or css_property_equal(source, decl, "contain-intrinsic-block-size"): return WEB_INTRINSIC_HEIGHT
    return -1

unsafe fn web_overflow(source: string, start: i64, end: i64) -> i64:
    let size: i64 = end - start
    if css_range_equal(source, start, size, "visible"): return 0
    if css_range_equal(source, start, size, "clip"): return 1
    if css_range_equal(source, start, size, "hidden"): return WEB_OVERFLOW_HIDDEN
    if css_range_equal(source, start, size, "scroll"): return 3
    if css_range_equal(source, start, size, "auto") or css_range_equal(source, start, size, "overlay"): return 4
    return -2

unsafe fn web_containment(p: ptr<char>, start: i64, end: i64) -> i64:
    let source: string = p as string
    if css_range_equal(source, start, end - start, "none"): return 0
    if css_range_equal(source, start, end - start, "strict"): return WEB_CONTAIN_SIZE | WEB_CONTAIN_LAYOUT | WEB_CONTAIN_PAINT | WEB_CONTAIN_STYLE
    if css_range_equal(source, start, end - start, "content"): return WEB_CONTAIN_LAYOUT | WEB_CONTAIN_PAINT | WEB_CONTAIN_STYLE
    let flags: i64 = 0
    let at: i64 = start
    while at < end:
        let stop: i64 = at
        while stop < end and css_ident_byte(p[stop]): stop += 1
        let flag: i64 = 0
        if css_range_equal(source, at, stop - at, "size"): flag = WEB_CONTAIN_SIZE
        elif css_range_equal(source, at, stop - at, "inline-size"): flag = WEB_CONTAIN_INLINE_SIZE
        elif css_range_equal(source, at, stop - at, "layout"): flag = WEB_CONTAIN_LAYOUT
        elif css_range_equal(source, at, stop - at, "paint"): flag = WEB_CONTAIN_PAINT
        elif css_range_equal(source, at, stop - at, "style"): flag = WEB_CONTAIN_STYLE
        if flag == 0 or (flags & flag) != 0: return -2
        flags |= flag
        at = css_trivia(p, stop, end)
        if at < 0: return -2
    let size: i64 = WEB_CONTAIN_SIZE | WEB_CONTAIN_INLINE_SIZE
    if flags == 0 or (flags & size) == size: return -2
    return flags

unsafe fn web_property(source: string, decl: ptr<CssDeclaration>, field: i64, value: ptr<WebValue>, math: ptr<Buffer<WebMathNode>>) -> bool:
    let p: ptr<char> = source as ptr<char>
    let start: i64 = decl.value_start
    let end: i64 = start + decl.value_length
    let result: i64 = -2
    value.field = field
    let keyword: i64 = 0
    if css_value_equal(source, decl, "inherit"): keyword = WEB_VALUE_INHERIT
    elif css_value_equal(source, decl, "initial"): keyword = WEB_VALUE_INITIAL
    elif css_value_equal(source, decl, "unset"): keyword = WEB_VALUE_UNSET
    elif css_value_equal(source, decl, "revert"): keyword = WEB_VALUE_REVERT
    elif css_value_equal(source, decl, "revert-layer"): keyword = WEB_VALUE_REVERT_LAYER
    if keyword != 0:
        for slot in 0..9: value.values[slot] = keyword
        return true
    if field == WEB_CONTENT:
        return web_generated_content(p, start, end, "", 0, 0 as ptr<HtmlNode>, 0 as ptr<HtmlAttribute>, 0 as ptr<char>, 0) >= -1
    if field == WEB_TRANSFORM_PROPERTY:
        value.values[0] = web_transform_read(p, start, end, math)
        return value.values[0] >= 0
    if field == WEB_TRANSFORM_ORIGIN_PROPERTY: return web_transform_origin(p, start, end, &value.values[0], math)
    if field == WEB_ANIMATION_ALL: return web_animation_shorthand(p, start, end, &value.values[0])
    if field >= WEB_ANIMATION_BASE and field < WEB_ANIMATION_ALL:
        value.values[0] = web_animation_value(p, start, end, field - WEB_ANIMATION_BASE)
        return value.values[0] != WEB_ANIMATION_BAD
    if field >= WEB_TRANSITION_BASE and field <= WEB_TRANSITION_ALL:
        return web_transition_parse(p, start, end, field - WEB_TRANSITION_BASE, &value.values[0])
    if field == WEB_OVERFLOW_ALL:
        let stop: i64 = web_component_scan(p, start, end, true)
        let first: i64 = web_overflow(source, start, stop)
        let next: i64 = css_trivia(p, stop, end)
        if first < 0 or next < 0: return false
        let second: i64 = first
        if next < end: second = web_overflow(source, next, end)
        if second < 0: return false
        value.values[0] = first
        value.values[1] = second
        return true
    if field == WEB_OVERFLOW_X or field == WEB_OVERFLOW_Y: result = web_overflow(source, start, end)
    elif field == WEB_CONTAIN_FIELD: result = web_containment(p, start, end)
    elif field == WEB_FLOAT_FIELD:
        if css_value_equal(source, decl, "none"): result = 0
        elif css_value_equal(source, decl, "left") or css_value_equal(source, decl, "inline-start"): result = 1
        elif css_value_equal(source, decl, "right") or css_value_equal(source, decl, "inline-end"): result = 2
    elif field == WEB_VISIBILITY_FIELD:
        if css_value_equal(source, decl, "visible"): result = 0
        elif css_value_equal(source, decl, "hidden"): result = 1
    elif field == WEB_CLIP_FIELD: return web_clip_parse(p, start, end, &value.values[0], math)
    elif field == WEB_INDENT_FIELD: return web_indent_parse(p, start, end, &value.values[0], math)
    elif field == WEB_OVERFLOW_CLIP_MARGIN: return web_overflow_clip_margin(p, start, end, &value.values[0], math)
    elif field == WEB_OPACITY_FIELD: result = web_read_opacity(p, start, end, math)
    elif field == WEB_INTRINSIC_SIZE or field == WEB_INTRINSIC_WIDTH or field == WEB_INTRINSIC_HEIGHT:
        let at: i64 = start
        if not web_intrinsic_size_value(p, &at, end, &value.values[0], math): return false
        if field == WEB_INTRINSIC_SIZE:
            value.values[1] = value.values[0]
            if at < end and not web_intrinsic_size_value(p, &at, end, &value.values[1], math): return false
        return at == end
    elif field == WEB_POSITION_FIELD:
        if css_value_equal(source, decl, "static"): result = WEB_POSITION_STATIC
        elif css_value_equal(source, decl, "relative"): result = WEB_POSITION_RELATIVE
        elif css_value_equal(source, decl, "absolute"): result = WEB_POSITION_ABSOLUTE
        elif css_value_equal(source, decl, "fixed"): result = WEB_POSITION_FIXED
        elif css_value_equal(source, decl, "sticky"): result = WEB_POSITION_STICKY
    elif field == WEB_INSET_ALL: return web_inset_shorthand(p, start, end, value, math)
    elif field >= WEB_TOP_FIELD and field < WEB_TOP_FIELD + 4: return web_read_inset(p, start, end, &value.values[0], math)
    elif field == WEB_Z_INDEX_FIELD: return web_read_z_index(source, decl, &value.values[0])
    elif field == 0: result = web_color(source, decl)
    elif field == WEB_BACKGROUND_ALL: return web_background(source, decl, value, 0)
    elif field == 1: return web_background(source, decl, value, 1)
    elif field == WEB_GRADIENT_ALL: return web_background(source, decl, value, 2)
    elif field == WEB_SHADOW_ALL: return web_shadow(source, decl, value)
    elif field == 2:
        if css_value_equal(source, decl, "none"): result = 0
        elif css_value_equal(source, decl, "inline") or css_value_equal(source, decl, "inline-block"): result = WEB_INLINE
        elif css_value_equal(source, decl, "block") or css_value_equal(source, decl, "list-item"): result = WEB_BLOCK
        elif css_value_equal(source, decl, "flow-root"): result = WEB_FLOW_ROOT
        elif css_value_equal(source, decl, "contents"): result = WEB_BOXLESS
        elif css_value_equal(source, decl, "flex"): result = WEB_FLEX
        elif css_value_equal(source, decl, "grid"): result = WEB_GRID
        elif css_value_equal(source, decl, "table"): result = WEB_TABLE
        elif css_value_equal(source, decl, "table-row"): result = WEB_TABLE_ROW
        elif css_value_equal(source, decl, "table-cell"): result = WEB_TABLE_CELL
        elif css_value_equal(source, decl, "table-row-group"): result = WEB_TABLE_ROW_GROUP
        elif css_value_equal(source, decl, "table-header-group"): result = WEB_TABLE_HEADER_GROUP
        elif css_value_equal(source, decl, "table-footer-group"): result = WEB_TABLE_FOOTER_GROUP
    elif field == WEB_MARGIN_ALL or field == WEB_PADDING_ALL: return web_edges(p, start, end, field == WEB_MARGIN_ALL, value, math)
    elif field >= WEB_MARGIN_INLINE and field <= WEB_PADDING_BLOCK: return web_logical_pair(p, start, end, field <= WEB_MARGIN_BLOCK, value, math)
    elif field >= 3 and field <= 6: return web_read_inset(p, start, end, &value.values[0], math)
    elif field == WEB_BORDER_ALL or (field >= WEB_BORDER_SIDE and field < WEB_BORDER_SIDE + 4):
        return web_border(p, start, end, &value.values[0], math)
    elif field >= WEB_BORDER_WIDTHS and field <= WEB_BORDER_COLORS:
        return web_border_sides(p, start, end, field - WEB_BORDER_WIDTHS, &value.values[0], math)
    elif field >= WEB_BORDER_WIDTH and field < WEB_BORDER_COLOR + 4:
        result = web_border_component(p, start, end, (field - WEB_BORDER_WIDTH) / 4, math)
    elif field == WEB_FONT_ALL: return web_font_shorthand(p, start, end, value, math)
    elif field == 19: result = web_font_size(p, start, end, math)
    elif field == 20: result = web_font_family(p, start, end)
    elif field == 21: result = web_font_weight(p, start, end)
    elif field == 22:
        if css_value_equal(source, decl, "normal"): result = 0
        elif css_value_equal(source, decl, "italic"): result = 2
        elif css_value_equal(source, decl, "oblique"): result = 1
    elif field == 23: result = web_line_height(p, start, end, math)
    elif field == 24:
        if css_value_equal(source, decl, "left") or css_value_equal(source, decl, "start"): result = 0
        elif css_value_equal(source, decl, "center"): result = 1
        elif css_value_equal(source, decl, "right") or css_value_equal(source, decl, "end"): result = 2
    elif field == 25:
        if css_value_equal(source, decl, "none"): result = 0
        elif css_value_equal(source, decl, "underline"): result = 1
    elif field == 26:
        if css_value_equal(source, decl, "content-box"): result = 0
        elif css_value_equal(source, decl, "border-box"): result = 1
    elif field == WEB_GAP_ALL:
        let stop: i64 = web_component_end(p, start, end)
        value.values[0] = web_length(p, start, stop, math)
        value.values[1] = value.values[0]
        let next: i64 = css_trim_start(p, stop, end)
        if next < end: value.values[1] = web_length(p, next, end, math)
        return value.values[0] >= 0 and value.values[1] >= 0
    elif field == WEB_FLEX_FLOW_ALL: return web_flex_flow(source, start, end, value)
    elif field == 28: result = web_flex_direction(source, start, end - start)
    elif field == 29: result = web_flex_wrap(source, start, end - start)
    elif field == WEB_GRID_ALL or field == WEB_GRID_ROWS_ALL: return web_grid_tracks(p, start, end, value, math)
    elif field == WEB_GRID_AUTO_ROW: result = web_grid_track(p, start, end, true, math)
    elif field == 31:
        if css_value_equal(source, decl, "normal"): result = 0
        elif css_value_equal(source, decl, "nowrap"): result = 1
        elif css_value_equal(source, decl, "pre"): result = 2
        elif css_value_equal(source, decl, "pre-wrap"): result = 3
        elif css_value_equal(source, decl, "pre-line"): result = 4
    elif field == 33: result = web_box_align(source, decl, false)
    elif field == 34:
        if css_value_equal(source, decl, "auto"): result = WEB_AUTO
        else: result = web_box_align(source, decl, false)
    elif field == 35 or field == 59: result = web_box_align(source, decl, true)
    elif field == WEB_FLEX_ALL: return web_flex(p, start, end, value, math)
    elif field == 36 or field == 37: result = web_flex_factor(p, start, end)
    elif field == 38: result = web_flex_basis(p, start, end, math)
    elif field == 57:
        if css_value_equal(source, decl, "fill"): result = 0
        elif css_value_equal(source, decl, "contain"): result = 1
        elif css_value_equal(source, decl, "cover"): result = 2
        elif css_value_equal(source, decl, "none"): result = 3
        elif css_value_equal(source, decl, "scale-down"): result = 4
    elif field == 58: result = web_aspect(p, start, end)
    elif (field >= 7 and field <= 15) or field == 18 or field == 27 or field == 32 or field == 60:
        result = web_length(p, start, end, math)
        if (field == 11 or field == 14) and css_value_equal(source, decl, "auto"): result = WEB_AUTO
        if (field == 12 or field == 60) and css_value_equal(source, decl, "none"): result = WEB_AUTO
        if field == 11 and css_value_equal(source, decl, "fit-content"): result = WEB_FIT
    if field < 0 or result == -2: return false
    value.values[0] = result
    return true

unsafe fn web_preflight_value(source: string, decl: ptr<CssDeclaration>, value: ptr<WebValue>, math: ptr<Buffer<WebMathNode>>):
    let p: ptr<char> = source as ptr<char>
    if web_var_name(p + decl.property_start, decl.property_length):
        value.field = -1
        if web_var_declaration_valid(p, decl.value_start, decl.value_start + decl.value_length): value.field = WEB_CUSTOM_PROPERTY
        return
    let field: i64 = web_property_field(source, decl)
    value.field = field
    if field < 0: return
    value.deferred = web_var_next(p, decl.value_start, decl.value_start + decl.value_length) >= 0
    if value.deferred:
        if not web_var_syntax(p, decl.value_start, decl.value_start + decl.value_length): value.field = -1
    else:
        let saved: i64 = math.storage.len
        if not web_property(source, decl, field, value, math):
            value.field = -1
            math.storage.len = saved

unsafe fn web_supports_condition(p: ptr<char>, start: i64, end: i64) -> i64:
    if end - start > 4096: return -1
    return web_supports_query(p, start, end, 0)

unsafe fn web_supports_query(p: ptr<char>, start: i64, end: i64, depth: i64) -> i64:
    if depth >= 8: return -1
    let i: i64 = css_trivia(p, start, end)
    if i < 0: return -1
    end = css_value_end(p, i, end)
    let negate: bool = false
    if end - i > 3 and css_range_equal(p as string, i, 3, "not"):
        let next: i64 = css_trivia(p, i + 3, end)
        if next > i + 3:
            negate = true
            i = next
    let result: i64 = web_supports_operand(p, &i, end, depth)
    if result < 0: return -1
    let join: i64 = 0
    while i < end:
        if negate: return -1
        i = css_trivia(p, i, end)
        if i < 0: return -1
        if i == end: break
        let word: i64 = i
        while i < end and css_ident_byte(p[i]): i += 1
        let op: i64 = 0
        if css_range_equal(p as string, word, i - word, "and"): op = 1
        elif css_range_equal(p as string, word, i - word, "or"): op = 2
        let next: i64 = css_trivia(p, i, end)
        if op == 0 or (join != 0 and join != op) or next <= i or next == end: return -1
        join = op
        i = next
        let right: i64 = web_supports_operand(p, &i, end, depth)
        if right < 0: return -1
        if op == 1: result = min(result, right)
        else: result = max(result, right)
    if negate: return 1 - result
    return result

unsafe fn web_supports_operand(p: ptr<char>, at: ptr<i64>, end: i64, depth: i64) -> i64:
    if at[0] >= end: return -1
    let name: i64 = at[0]
    while at[0] < end and css_ident_byte(p[at[0]]): at[0] += 1
    let length: i64 = at[0] - name
    if at[0] == end or p[at[0]] != '(': return -1
    let start: i64 = at[0] + 1
    at[0] = start
    let close: i64 = css_find_delimiter(p, at, end, ')', ')')
    if close < 0 or close == end: return -1
    at[0] += 1
    let left: i64 = css_trivia(p, start, close)
    if left < 0: return -1
    let right: i64 = css_value_end(p, left, close)
    if length > 0:
        if css_range_equal(p as string, name, length, "selector"):
            let stop: i64 = right
            let pseudo: i64 = web_generated_selector(p, left, &stop)
            if pseudo >= 0 and ((pseudo > 0 and left == stop) or css_selector_supported(p, left, stop)): return 1
        return 0
    if left == right: return 0
    let colon: i64 = left
    if css_find_delimiter(p, &colon, right, ':', ':') < 0: return -1
    if colon == right:
        let nested: i64 = web_supports_query(p, left, right, depth + 1)
        if nested >= 0: return nested
        # A balanced unfamiliar condition is false, but a broken logical condition is not negatable.
        if p[left] == '(' or (right - left > 3 and css_range_equal(p as string, left, 3, "not") and css_trivia(p, left + 3, right) > left + 3): return -1
        return 0
    return web_supports_declaration(p, left, right)

unsafe fn web_supports_declaration(p: ptr<char>, left: i64, right: i64) -> i64:
    let delimiter: i64 = left
    if css_find_delimiter(p, &delimiter, right, ';', ';') != right: return -1
    let next: i64 = left
    let declaration: CssDeclaration
    if css_read_declaration(p, &next, right, &declaration) != 0 or next != right: return 0
    return web_supports_value(p as string, &declaration)

unsafe fn web_supports_value(source: string, declaration: ptr<CssDeclaration>) -> i64:
    let at: i64 = declaration.value_start
    let end: i64 = at + declaration.value_length
    if css_scan_delimiter(source as ptr<char>, &at, end, '\0', '\0', true) != end: return 0
    let value: WebValue
    let math: Buffer<WebMathNode>
    defer buffer_free(&math)
    web_preflight_value(source, declaration, &value, &math)
    if value.field == WEB_CUSTOM_PROPERTY: return 1
    if value.field < 0: return 0
    # These values establish margin boundaries, but their other layout/paint effects are not implemented.
    if value.field == WEB_CONTAIN_FIELD or value.field == WEB_FLOAT_FIELD or value.field == WEB_OVERFLOW_ALL or value.field == WEB_OVERFLOW_X or value.field == WEB_OVERFLOW_Y: return 0
    # Incomplete display modes are not feature support, even when their margin boundary works.
    if value.field == 2 and not value.deferred:
        if value.values[0] == WEB_FLOW_ROOT or css_value_equal(source, declaration, "inline-block") or css_value_equal(source, declaration, "list-item"): return 0
    return 1

unsafe fn web_supports_api(p: ptr<char>, length: i64, property: i64) -> i64:
    if property < 0:
        if web_supports_condition(p, 0, length) > 0: return 1
        let first: i64 = css_trivia(p, 0, length)
        if first < 0: return 0
        if web_supports_declaration(p, first, css_value_end(p, first, length)) > 0: return 1
        return 0
    if property == 0 or property >= length or p[property] != ':' or not css_ident_start(p, 0, property): return 0
    for i in 0..property:
        if not css_ident_byte(p[i]): return 0
    let at: i64 = 0
    let decl: CssDeclaration
    if css_read_declaration(p, &at, length, &decl) != 0 or at != length or decl.important: return 0
    let delimiter: i64 = 0
    if css_find_delimiter(p, &delimiter, length, ';', ';') != length: return 0
    if not web_var_declaration_valid(p, decl.value_start, decl.value_start + decl.value_length): return 0
    return web_supports_value(p as string, &decl)

unsafe fn web_win(state: ptr<WebDeclarations>, field: i64, rank: i64, value: i64):
    let item: ptr<WebWinner> = &state.style[field]
    if state.rollback == (0 as ptr<WebRollback>):
        if value == WEB_VALUE_REVERT or value == WEB_VALUE_REVERT_LAYER: value = WEB_VALUE_UNSET
        if rank >= item.rank: item[0] = WebWinner(rank, value, 0)
        return
    if item.rank > 0: return
    let limit: ptr<WebRollback> = &state.rollback[field]
    if not web_rollback_allows(limit, rank): return
    if value != WEB_VALUE_REVERT and value != WEB_VALUE_REVERT_LAYER:
        item[0] = WebWinner(rank, value, item.flags)
        return
    if web_rank_tier(rank) >= 3: item.flags |= WEB_WIN_NO_ANIMATION
    if value == WEB_VALUE_REVERT: item.flags |= WEB_WIN_NO_HINT
    if not web_rollback_cutoff(limit, rank, value): item[0] = WebWinner(rank, WEB_VALUE_UNSET, item.flags)

unsafe fn web_win_series(state: ptr<WebDeclarations>, value: ptr<WebValue>, rank: i64, first: i64, count: i64):
    let i: i64 = 0
    while i < count:
        web_win(state, first + i, rank, value.values[i])
        i += 1

unsafe fn web_choose(state: ptr<WebDeclarations>, value: ptr<WebValue>, rank: i64):
    if value.field == WEB_ALL_PROPERTIES:
        for i in 0..WEB_WINNERS:
            web_win(state, i, rank, value.values[0])
    elif value.field == WEB_INSET_ALL: web_win_series(state, value, rank, WEB_TOP_FIELD, 4)
    elif value.field == WEB_OVERFLOW_ALL: web_win_series(state, value, rank, WEB_OVERFLOW_X, 2)
    elif value.field == WEB_CLIP_FIELD: web_win_series(state, value, rank, WEB_CLIP_FIELD, 5)
    elif value.field == WEB_INDENT_FIELD: web_win_series(state, value, rank, WEB_INDENT_FIELD, 2)
    elif value.field == WEB_OVERFLOW_CLIP_MARGIN: web_win_series(state, value, rank, WEB_OVERFLOW_CLIP_MARGIN, 2)
    elif value.field == WEB_INTRINSIC_SIZE: web_win_series(state, value, rank, WEB_INTRINSIC_WIDTH, 2)
    elif value.field == WEB_PADDING_ALL or value.field == WEB_MARGIN_ALL:
        let side: i64 = 0
        let start: i64 = 7
        if value.field == WEB_MARGIN_ALL: start = 3
        while side < 4:
            web_win(state, start + side, rank, value.values[side])
            side += 1
    elif value.field == WEB_BORDER_ALL or (value.field >= WEB_BORDER_SIDE and value.field < WEB_BORDER_SIDE + 4):
        for side in 0..4:
            if value.field != WEB_BORDER_ALL and value.field != WEB_BORDER_SIDE + side: continue
            for kind in 0..3: web_win(state, WEB_BORDER_WIDTH + kind * 4 + side, rank, value.values[kind])
    elif value.field >= WEB_BORDER_WIDTHS and value.field <= WEB_BORDER_COLORS:
        web_win_series(state, value, rank, WEB_BORDER_WIDTH + (value.field - WEB_BORDER_WIDTHS) * 4, 4)
    elif value.field == WEB_FONT_ALL: web_win_series(state, value, rank, 19, 5)
    elif value.field == WEB_GRADIENT_ALL or value.field == WEB_BACKGROUND_ALL:
        web_win_series(state, value, rank, 39, 5)
        if value.field == WEB_BACKGROUND_ALL: web_win(state, 1, rank, value.values[5])
    elif value.field == WEB_SHADOW_ALL: web_win_series(state, value, rank, 44, 5)
    elif value.field == WEB_GRID_ALL:
        web_win(state, 30, rank, value.values[0])
        let i: i64 = 0
        while i < 8:
            web_win(state, 49 + i, rank, value.values[i + 1])
            i += 1
    elif value.field == WEB_GRID_ROWS_ALL: web_win_series(state, value, rank, WEB_GRID_ROWS_COUNT, 9)
    elif value.field == WEB_GAP_ALL:
        web_win(state, 32, rank, value.values[0])
        web_win(state, 27, rank, value.values[1])
    elif value.field == WEB_FLEX_ALL: web_win_series(state, value, rank, 36, 3)
    elif value.field == WEB_FLEX_FLOW_ALL: web_win_series(state, value, rank, 28, 2)
    elif value.field >= WEB_MARGIN_INLINE and value.field <= WEB_PADDING_BLOCK:
        let start: i64 = 3
        let end: i64 = 5
        if value.field == WEB_MARGIN_INLINE or value.field == WEB_PADDING_INLINE:
            start = 6
            end = 4
        if value.field >= WEB_PADDING_INLINE:
            start += 4
            end += 4
        web_win(state, start, rank, value.values[0])
        web_win(state, end, rank, value.values[1])
    else: web_win(state, value.field, rank, value.values[0])

unsafe fn web_choose_value(state: ptr<WebDeclarations>, value: ptr<WebValue>, rank: i64):
    if value.field == WEB_CONTENT: web_win(state, WEB_WIN_CONTENT, rank, value.values[0])
    elif value.field == WEB_TRANSFORM_PROPERTY: web_win(state, WEB_WIN_TRANSFORM, rank, value.values[0])
    elif value.field == WEB_TRANSFORM_ORIGIN_PROPERTY: web_win_series(state, value, rank, WEB_WIN_TRANSFORM + 1, 2)
    elif value.field == WEB_ANIMATION_ALL: web_win_series(state, value, rank, WEB_WIN_ANIMATION, WEB_ANIMATION_FIELDS)
    elif value.field >= WEB_ANIMATION_BASE and value.field < WEB_ANIMATION_ALL:
        let field: i64 = value.field - WEB_ANIMATION_BASE
        web_win(state, WEB_WIN_ANIMATION + field, rank, value.values[0])
    elif value.field == WEB_TRANSITION_ALL: web_win_series(state, value, rank, WEB_WIN_TRANSITION, WEB_TRANSITION_FIELDS * 2)
    elif value.field >= WEB_TRANSITION_BASE and value.field < WEB_TRANSITION_ALL:
        let field: i64 = value.field - WEB_TRANSITION_BASE
        web_win(state, WEB_WIN_TRANSITION + field, rank, value.values[0])
        web_win(state, WEB_WIN_TRANSITION + WEB_TRANSITION_FIELDS + field, rank, value.values[1])
    else: web_choose(state, value, rank)

unsafe fn web_bind_animation_name(names: ptr<WebAnimationNames>, source: string, value: ptr<WebValue>):
    if value.field == WEB_ANIMATION_ALL or value.field == WEB_ANIMATION_BASE + WEB_ANIMATION_NAME:
        value.values[0] = web_animation_name(names, source, value.values[0])

unsafe fn web_submit_value(state: ptr<WebDeclarations>, value: ptr<WebValue>, rank: i64) -> i64:
    if state.record: return buffer_push(state.candidates, WebCascadeValue(value[0], rank))
    web_choose_value(state, value, rank)
    return 0

unsafe fn web_candidate_order(a: ptr<char>, b: ptr<char>) -> i32:
    let left: ptr<WebCascadeValue> = a as ptr<WebCascadeValue>
    let right: ptr<WebCascadeValue> = b as ptr<WebCascadeValue>
    if left.rank > right.rank: return -1
    if left.rank < right.rank: return 1
    return 0

unsafe fn web_replay_values(state: ptr<WebDeclarations>, content: ptr<WebContentValue>):
    let count: i64 = buffer_len(state.candidates)
    if count == 0: return
    let history: ptr<WebCascadeValue> = buffer_data(state.candidates)
    let has_rollback: bool = false
    for i in 0..count:
        let value: i64 = history[i].value.values[0]
        if history[i].value.deferred or value == WEB_VALUE_REVERT or value == WEB_VALUE_REVERT_LAYER:
            has_rollback = true
            break
    let rollback: [124]WebRollback  # WEB_WINNERS
    if has_rollback:
        if count > 1: qsort(history as ptr<char>, count as u64, sizeof(WebCascadeValue) as u64, callback(web_candidate_order))
        state.rollback = &rollback[0]
    for i in 0..count:
        let item: ptr<WebCascadeValue> = &history[i]
        if item.value.field == WEB_CONTENT and item.value.deferred:
            if state.style[WEB_WIN_CONTENT].rank > 0 or not web_rollback_allows(&rollback[WEB_WIN_CONTENT], item.rank): continue
            let idx: i64 = item.value.values[0]
            let declaration: ptr<CssDeclaration> = &content.declarations[idx - 1]
            let start: i64 = declaration.value_start
            let used: i64 = 0
            let value: i64 = WEB_VALUE_UNSET
            if web_var_expand(state.vars, content.source as ptr<char>, start, start + declaration.value_length, &content.text[0], &used, 0):
                value = web_var_keyword(&content.text[0], used)
                if value == 0 and used > 0:
                    content.length = used
                    value = idx
            web_win(state, WEB_WIN_CONTENT, item.rank, value)
        else: web_choose_value(state, &item.value, item.rank)
    state.rollback = 0 as ptr<WebRollback>
    state.candidates.storage.len = 0

unsafe fn web_collect_value(state: ptr<WebDeclarations>, source: string, decl: ptr<CssDeclaration>, value: ptr<WebValue>, rank: i64) -> i64:
    if value.field == WEB_CUSTOM_PROPERTY:
        return web_var_declare(state.vars, state.layout, state.node, source, decl, rank, state.record)
    elif value.field == WEB_CONTENT:
        # Real elements do not use generated text; the pseudo cascade submits it below.
        return 0
    elif value.field >= 0:
        if value.deferred:
            return buffer_push(state.pending, WebPending(source, decl[0], rank, value.field))
        return web_submit_value(state, value, rank)
    return 0

unsafe fn web_finish_values(state: ptr<WebDeclarations>, viewport_units: ptr<bool>, content: ptr<WebContentValue>) -> i64:
    web_var_finish(state.vars)
    let pending: ptr<WebPending> = buffer_data(state.pending)
    let count: i64 = buffer_len(state.pending)
    let bytes: [4097]char
    for i in 0..count:
        let item: ptr<WebPending> = &pending[i]
        let declaration: CssDeclaration = item.declaration
        let p: ptr<char> = item.source as ptr<char>
        let used: i64 = 0
        let value: WebValue
        let ok: bool = web_var_expand(state.vars, p, declaration.value_start, declaration.value_start + declaration.value_length, &bytes[0], &used, 0)
        declaration.value_start = css_trim_start(&bytes[0], 0, used)
        declaration.value_length = css_trim_end(&bytes[0], declaration.value_start, used) - declaration.value_start
        bytes[used] = '\0'
        if ok and not viewport_units[0]: viewport_units[0] = web_has_viewport_units(&bytes[0], used)
        let saved: i64 = state.math.storage.len
        if not ok or declaration.value_length == 0 or not web_property((&bytes[0]) as string, &declaration, item.field, &value, state.math):
            state.math.storage.len = saved
            value.field = item.field
            for field in 0..9: value.values[field] = WEB_VALUE_UNSET
        web_bind_animation_name(state.animation_names, (&bytes[0]) as string, &value)
        let submitted: i64 = web_submit_value(state, &value, item.rank)
        if submitted < 0: return submitted
    web_replay_values(state, content)
    return 0

# UA, author and inline normal declarations, then author, inline and UA important ones.
fn web_rule_rank(layer_order: i64, specificity: i64, important: bool, author: bool, order: i64) -> i64:
    let tier: i64 = 0
    if author: tier = 1
    if important:
        tier = 5
        if author: tier = 3
    return (tier * CSS_CASCADE_TIER_STRIDE + css_rule_priority(layer_order, specificity, important)) * WEB_SOURCE_ORDER_STRIDE + order

unsafe fn web_inline_style(state: ptr<WebDeclarations>, bytes: ptr<char>, length: i64, viewport_units: ptr<bool>) -> i64:
    if not viewport_units[0]: viewport_units[0] = web_has_viewport_units(bytes, length)
    let source: string = bytes as string
    let i: i64 = 0
    while i < length:
        css_skip_space(bytes, &i, length)
        if i == length: break
        let comment: i64 = css_skip_comment(bytes, &i, length)
        if comment < 0: break
        if comment > 0: continue
        if bytes[i] == ';':
            i += 1
            continue
        let start: i64 = i
        let decl: CssDeclaration
        let result: i64 = css_read_declaration(bytes, &i, length, &decl)
        if result < 0 or i <= start: break
        if result == 0:
            let value: WebValue
            web_preflight_value(source, &decl, &value, state.math)
            if not value.deferred: web_bind_animation_name(state.animation_names, source, &value)
            let tier: i64 = 2
            if decl.important: tier = 4
            let rank: i64 = tier * CSS_CASCADE_TIER_STRIDE * WEB_SOURCE_ORDER_STRIDE + start
            let collected: i64 = web_collect_value(state, source, &decl, &value, rank)
            if collected < 0: return collected
    return 0

unsafe fn web_inherited(style: ptr<BrowserStyle>, parent: ptr<BrowserStyle>):
    style.opacity = WEB_OPAQUE
    style.color = 0
    style.paint_color_inherited = true
    style.font = 16
    style.weight = 400
    style.line_height = WEB_AUTO
    if parent != (0 as ptr<BrowserStyle>):
        style.color = parent.color
        style.font = parent.font
        style.family = parent.family
        style.weight = parent.weight
        style.italic = parent.italic
        style.line_height = parent.line_height
        style.align = parent.align
        style.underline = parent.underline
        style.whitespace = parent.whitespace
        style.invisible = parent.invisible
        style.clip_owner = parent.clip_owner
        style.indent = parent.indent
        style.indent_mode = parent.indent_mode
    style.background = -1
    style.display = WEB_INLINE
    style.width = WEB_AUTO
    style.max_width = WEB_AUTO
    style.height = WEB_AUTO
    style.max_height = WEB_AUTO
    style.columns = 1
    style.tracks[0] = 100 * WEB_TRACK_SCALE
    style.grid_auto_row = WEB_AUTO
    style.z_index = WEB_Z_AUTO
    style.align_self = WEB_AUTO
    style.shrink = 100
    style.basis = WEB_AUTO
    style.position = WEB_POSITION_STATIC
    for side in 0..4:
        style.inset[side] = WEB_INSET_AUTO
        style.clip[side] = WEB_INSET_AUTO
        style.border_width[side] = 3
        style.border_color[side] = WEB_CURRENT_COLOR
    style.transition[WEB_TRANSITION_FIELDS + WEB_TRANSITION_PROPERTY] = WEB_TRANSITION_IGNORED
    style.transform.origin_x = WEB_TRANSFORM_CENTER
    style.transform.origin_y = WEB_TRANSFORM_CENTER

fn web_transform_origin_value(item: WebWinner, inherited: i64, font: i64, root: i64) -> i64:
    if item.rank == 0 or item.value == WEB_VALUE_UNSET or item.value == WEB_VALUE_INITIAL: return WEB_TRANSFORM_CENTER
    if item.value == WEB_VALUE_INHERIT: return inherited
    if item.value > 0: return web_math_bind(item.value, font, root)
    return item.value

unsafe fn web_apply_transform(style: ptr<BrowserStyle>, parent: ptr<BrowserStyle>, winners: ptr<WebWinner>, root: i64):
    let prior: WebTransformStyle = WebTransformStyle(0, 0, 0, WEB_TRANSFORM_CENTER, WEB_TRANSFORM_CENTER)
    if parent != (0 as ptr<BrowserStyle>): prior = parent.transform
    let item: WebWinner = winners[0]
    if item.rank > 0:
        if item.value == WEB_VALUE_INHERIT:
            style.transform.list = prior.list
            style.transform.font = prior.font
            style.transform.root = prior.root
        elif item.value > 0:
            style.transform.list = item.value
            style.transform.font = style.font
            style.transform.root = root
    style.transform.origin_x = web_transform_origin_value(winners[1], prior.origin_x, style.font, root)
    style.transform.origin_y = web_transform_origin_value(winners[2], prior.origin_y, style.font, root)

unsafe fn web_apply_animation(style: ptr<BrowserStyle>, parent: ptr<BrowserStyle>, animation: ptr<WebWinner>, winners: ptr<WebWinner>):
    style.paint_color_inherited = winners[0].rank == 0 or winners[0].value == WEB_VALUE_INHERIT or winners[0].value == WEB_VALUE_UNSET
    style.paint_background_inherited = winners[1].rank > 0 and winners[1].value == WEB_VALUE_INHERIT
    let important: i64 = 3 * CSS_CASCADE_TIER_STRIDE * WEB_SOURCE_ORDER_STRIDE
    style.paint_color_important = winners[0].rank >= important or (winners[0].flags & WEB_WIN_NO_ANIMATION) != 0
    style.paint_background_important = winners[1].rank >= important or (winners[1].flags & WEB_WIN_NO_ANIMATION) != 0
    style.animation[WEB_ANIMATION_ITERATIONS] = 1000
    for i in 0..WEB_ANIMATION_FIELDS:
        let item: WebWinner = animation[i]
        if item.rank > 0:
            if item.value == WEB_VALUE_INHERIT and parent != (0 as ptr<BrowserStyle>): style.animation[i] = parent.animation[i]
            elif item.value > WEB_VALUE_INHERIT: style.animation[i] = item.value

unsafe fn web_apply_transition(style: ptr<BrowserStyle>, parent: ptr<BrowserStyle>, transition: ptr<WebWinner>):
    for i in 0..WEB_TRANSITION_FIELDS * 2:
        let item: WebWinner = transition[i]
        if item.rank > 0:
            if item.value == WEB_VALUE_INHERIT and parent != (0 as ptr<BrowserStyle>): style.transition[i] = parent.transition[i]
            elif item.value > WEB_VALUE_INHERIT: style.transition[i] = item.value

unsafe fn web_computed_field(style: ptr<BrowserStyle>, field: i64) -> i64:
    if field == 0: return style.color
    if field == 1: return style.background
    if field == 2: return style.display
    if field <= 6: return style.margin[field - 3]
    if field <= 10: return style.padding[field - 7]
    if field == 11: return style.width
    if field == 12: return style.max_width
    if field == 13: return style.min_width
    if field == 14: return style.height
    if field == 15: return style.min_height
    if field == 16 or field == 17: return 0  # Former uniform border slots.
    if field == 18: return style.radius
    if field == 19: return style.font
    if field == 20: return style.family
    if field == 21: return style.weight as i64
    if field == 22: return style.italic as i64
    if field == 23: return style.line_height
    if field == 24: return style.align
    if field == 25:
        if style.underline: return 1
        return 0
    if field == 26:
        if style.border_box: return 1
        return 0
    if field == 27: return style.column_gap
    if field == 28: return style.flex_direction
    if field == 29: return style.flex_wrap
    if field == 30: return style.columns
    if field == 31: return style.whitespace
    if field == 32: return style.row_gap
    if field == 33: return style.align_items
    if field == 34: return style.align_self
    if field == 35: return style.justify
    if field == 36: return style.grow
    if field == 37: return style.shrink
    if field == 38: return style.basis
    if field <= 43: return style.gradient[field - 39]
    if field <= 48: return style.shadow[field - 44]
    if field <= 56: return style.tracks[field - 49]
    if field == 57: return style.object_fit
    if field == 58: return style.aspect
    if field == 59: return style.align_content
    if field == 60: return style.max_height
    if field == WEB_POSITION_FIELD: return style.position
    if field == WEB_GRID_ROWS_COUNT: return style.grid_rows
    if field == WEB_GRID_AUTO_ROW: return style.grid_auto_row
    if field == WEB_Z_INDEX_FIELD: return style.z_index
    if field == WEB_OVERFLOW_X or field == WEB_OVERFLOW_Y: return style.overflow[field - WEB_OVERFLOW_X]
    if field == WEB_CONTAIN_FIELD: return style.containment
    if field == WEB_FLOAT_FIELD: return style.float_side
    if field == WEB_VISIBILITY_FIELD: return style.invisible as i64
    if field == WEB_CLIP_FIELD: return style.clipped as i64
    if field >= WEB_CLIP_TOP and field < WEB_CLIP_TOP + 4: return style.clip[field - WEB_CLIP_TOP]
    if field >= WEB_BORDER_COLOR and field < WEB_BORDER_COLOR + 4: return style.border_color[field - WEB_BORDER_COLOR]
    if field >= WEB_BORDER_STYLE and field < WEB_BORDER_COLOR: return style.border_style[field - WEB_BORDER_STYLE]
    if field >= WEB_BORDER_WIDTH and field < WEB_BORDER_STYLE: return web_border_edge(style, field - WEB_BORDER_WIDTH)
    if field == WEB_INDENT_FIELD: return style.indent
    if field == WEB_INDENT_FIELD + 1: return style.indent_mode
    if field == WEB_OVERFLOW_CLIP_MARGIN: return style.overflow_clip_margin
    if field == WEB_OVERFLOW_CLIP_MARGIN + 1: return style.overflow_clip_box
    if field == WEB_OPACITY_FIELD: return style.opacity
    if field == WEB_INTRINSIC_WIDTH: return style.intrinsic_width
    if field == WEB_INTRINSIC_HEIGHT: return style.intrinsic_height
    if field >= WEB_GRID_ROWS_FIRST and field < WEB_GRID_AUTO_ROW: return style.grid_row_tracks[field - WEB_GRID_ROWS_FIRST]
    return style.inset[field - WEB_TOP_FIELD]

unsafe fn web_bind_offset(v: i64, math: ptr<WebMathView>, font: i64, root: i64) -> i64:
    if v == WEB_INSET_AUTO: return v
    if web_math_handle(v): return web_math_bind(v, font, root)
    if v < 0: return 0 - web_bind_length(0 - v, math, font, root)
    return web_bind_length(v, math, font, root)

unsafe fn web_apply(style: ptr<BrowserStyle>, parent: ptr<BrowserStyle>, winners: ptr<WebWinner>, math: ptr<WebMathView>, root: ptr<i64>, is_root: bool):
    let initial: BrowserStyle
    web_inherited(&initial, 0 as ptr<BrowserStyle>)
    # Other em lengths use this element's font; font-size itself uses the parent's.
    let font: WebWinner = winners[19]
    if font.rank > 0:
        if font.value == WEB_VALUE_INITIAL: style.font = initial.font
        elif font.value != WEB_VALUE_UNSET and font.value != WEB_VALUE_INHERIT:
            let size: i64 = web_bind_length(font.value, math, style.font, root[0])
            style.font = max(1, min(128, web_pixels(size, style.font, math)))
    if is_root: root[0] = style.font
    let field: i64 = 0
    while field < WEB_FIELDS:
        let item: WebWinner = winners[field]
        if item.rank > 0 or (item.flags & WEB_WIN_NO_HINT) != 0:
            if field == 11: style.width_set = true
            elif field == 14: style.height_set = true
        if field != 16 and field != 17 and field != 19 and item.rank > 0 and item.value != WEB_VALUE_UNSET:
            let v: i64 = item.value
            if v == WEB_VALUE_INITIAL or v == WEB_VALUE_INHERIT:
                let from: ptr<BrowserStyle> = &initial
                if v == WEB_VALUE_INHERIT and parent != (0 as ptr<BrowserStyle>): from = parent
                v = web_computed_field(from, field)
            if (field >= 7 and field <= 15) or field == 18 or field == 23 or field == 27 or field == 32 or field == 38 or field == 60:
                v = web_bind_length(v, math, style.font, root[0])
            if field == 0: style.color = v
            elif field == 1: style.background = v
            elif field == 2: style.display = v
            elif field <= 6: style.margin[field - 3] = web_bind_offset(v, math, style.font, root[0])
            elif field <= 10: style.padding[field - 7] = v
            elif field == 11: style.width = v
            elif field == 12: style.max_width = v
            elif field == 13: style.min_width = v
            elif field == 14: style.height = v
            elif field == 15: style.min_height = v
            elif field == 18: style.radius = v
            elif field == 20: style.family = v
            elif field == 21: style.weight = v as i32
            elif field == 22: style.italic = v as i32
            elif field == 23:
                if v >= WEB_LINE_RATIO and v < WEB_VW: style.line_height = v
                else: style.line_height = web_pixels(v, style.font, math)
            elif field == 24: style.align = v
            elif field == 25: style.underline = v == 1
            elif field == 26: style.border_box = v == 1
            elif field == 27: style.column_gap = v
            elif field == 28: style.flex_direction = v
            elif field == 29: style.flex_wrap = v
            elif field == 30: style.columns = v
            elif field == 31: style.whitespace = v
            elif field == 32: style.row_gap = v
            elif field == 33: style.align_items = v
            elif field == 34: style.align_self = v
            elif field == 35: style.justify = v
            elif field == 36: style.grow = v
            elif field == 37: style.shrink = v
            elif field == 38: style.basis = v
            elif field <= 43: style.gradient[field - 39] = v
            elif field <= 48: style.shadow[field - 44] = v
            elif field <= 56: style.tracks[field - 49] = v / WEB_TRACK_SCALE * WEB_TRACK_SCALE + web_bind_length(v % WEB_TRACK_SCALE, math, style.font, root[0])
            elif field == 57: style.object_fit = v
            elif field == 58: style.aspect = v
            elif field == 59: style.align_content = v
            elif field == 60: style.max_height = v
            elif field == WEB_POSITION_FIELD: style.position = v
            elif field == WEB_GRID_ROWS_COUNT: style.grid_rows = v
            elif field == WEB_GRID_AUTO_ROW: style.grid_auto_row = web_bind_length(v, math, style.font, root[0])
            elif field == WEB_Z_INDEX_FIELD: style.z_index = v
            elif field == WEB_OVERFLOW_X or field == WEB_OVERFLOW_Y: style.overflow[field - WEB_OVERFLOW_X] = v
            elif field == WEB_CONTAIN_FIELD: style.containment = v
            elif field == WEB_FLOAT_FIELD: style.float_side = v
            elif field == WEB_VISIBILITY_FIELD: style.invisible = v == 1
            elif field == WEB_CLIP_FIELD: style.clipped = v == 1
            elif field >= WEB_CLIP_TOP and field < WEB_CLIP_TOP + 4: style.clip[field - WEB_CLIP_TOP] = web_bind_offset(v, math, style.font, root[0])
            elif field >= WEB_BORDER_COLOR and field < WEB_BORDER_COLOR + 4: style.border_color[field - WEB_BORDER_COLOR] = v
            elif field >= WEB_BORDER_STYLE and field < WEB_BORDER_COLOR: style.border_style[field - WEB_BORDER_STYLE] = v
            elif field >= WEB_BORDER_WIDTH and field < WEB_BORDER_STYLE:
                if item.value == WEB_VALUE_INITIAL or (item.value == WEB_VALUE_INHERIT and parent == (0 as ptr<BrowserStyle>)): v = 3
                style.border_width[field - WEB_BORDER_WIDTH] = web_bind_length(v, math, style.font, root[0])
            elif field == WEB_INDENT_FIELD: style.indent = web_bind_offset(v, math, style.font, root[0])
            elif field == WEB_INDENT_FIELD + 1: style.indent_mode = v
            elif field == WEB_OVERFLOW_CLIP_MARGIN: style.overflow_clip_margin = web_bind_offset(v, math, style.font, root[0])
            elif field == WEB_OVERFLOW_CLIP_MARGIN + 1: style.overflow_clip_box = v
            elif field == WEB_OPACITY_FIELD: style.opacity = v
            elif field == WEB_INTRINSIC_WIDTH: style.intrinsic_width = web_bind_length(v, math, style.font, root[0])
            elif field == WEB_INTRINSIC_HEIGHT: style.intrinsic_height = web_bind_length(v, math, style.font, root[0])
            elif field >= WEB_GRID_ROWS_FIRST and field < WEB_GRID_AUTO_ROW: style.grid_row_tracks[field - WEB_GRID_ROWS_FIRST] = web_bind_length(v, math, style.font, root[0])
            elif field >= WEB_TOP_FIELD and field < WEB_TOP_FIELD + 4:
                # Unlike nonnegative sizes, inset math is allowed to evaluate below zero.
                style.inset[field - WEB_TOP_FIELD] = web_bind_offset(v, math, style.font, root[0])
        field += 1

unsafe fn web_index_siblings(layout: ptr<CssLayoutContext>, order: ptr<CssSiblingOrder>) -> i64:
    let table: Buffer<i64>
    defer buffer_free(&table)
    let size: i64 = 8
    while size < layout.node_count * 2: size *= 2
    if buffer_reserve(&table, size) < 0: return -12
    let slots: ptr<i64> = buffer_data(&table)
    for i in 1..layout.node_count:
        let node: ptr<HtmlNode> = &layout.nodes[i]
        if node.kind != HTML_ELEMENT: continue
        order[i].index = 1
        if node.previous_element >= 0: order[i].index += order[node.previous_element].index
        # Index type positions by parent, namespace and tag; only HTML names are folded.
        let bucket: i64 = node.parent & (size - 1)
        if node.foreign: bucket = (bucket + 1) & (size - 1)
        let name: ptr<char> = html_node_name(layout.html_source, node) - node.namespace_length
        for j in 0..node.namespace_length + node.name_length:
            let c: i64 = name[j] as i64
            if not node.xml and c >= 65 and c <= 90: c += 32
            bucket = (bucket * 131 + c) & (size - 1)
        for probe in 0..32:
            let last: i64 = slots[bucket]
            if last == 0 or (layout.nodes[last].parent == node.parent and css_same_element_type(layout.html_source, node, &layout.nodes[last])):
                slots[bucket] = i
                order[i].previous_type = last
                order[i].type_index = order[last].type_index + 1
                order[i].type_reverse = 1
                break
            bucket = (bucket + 1) & (size - 1)
    let j: i64 = layout.node_count - 1
    while j > 0:
        let last: i64 = order[j].previous_type
        if last > 0: order[last].type_reverse = order[j].type_reverse + 1
        j -= 1
    return 0

unsafe fn web_finish_generated(state: ptr<WebDeclarations>, input: ptr<WebContentValue>, content: ptr<CssDeclaration>, style: ptr<BrowserStyle>, generated: ptr<WebGenerated>, attrs: ptr<HtmlAttribute>, html_size: i64, slot: i64) -> i64:
    # Keep the existing block fallback for generated table groups until table fixup is implemented.
    if style.display != WEB_INLINE and style.display != WEB_BLOCK and style.display != WEB_FLOW_ROOT and style.display != WEB_BOXLESS and style.display != WEB_TABLE_CELL and not web_table_group(style.display): return 0
    let entries: i64 = buffer_len(&generated.entries)
    if entries >= WEB_GENERATED_BOX_LIMIT: return 0
    let raw: ptr<char> = input.source as ptr<char>
    let start: i64 = content.value_start
    let end: i64 = start + content.value_length
    if input.length == 0 and web_var_next(raw, start, end) >= 0:
        let used: i64 = 0
        if not web_var_expand(state.vars, raw, start, end, &input.text[0], &used, 0) or used == 0: return 0
        input.length = used
    if input.length > 0:
        raw = &input.text[0]
        start = css_trim_start(raw, 0, input.length)
        end = css_trim_end(raw, start, input.length)
    let text: [4097]char
    let layout: ptr<CssLayoutContext> = state.layout
    let capacity: i64 = min(WEB_GENERATED_VALUE_LIMIT, WEB_GENERATED_TEXT_LIMIT - generated.text.len)
    let n: i64 = web_generated_content(raw, start, end, layout.html_source, html_size, &layout.nodes[state.node], attrs, &text[0], capacity)
    if n < 0: return 0
    let offset: i64 = generated.text.len
    if bytes_reserve(&generated.text, offset + n) < 0: return -12
    if buffer_push(&generated.entries, WebPseudo(style[0], offset, n)) < 0: return -12
    for i in 0..n: generated.text.data[offset + i] = text[i] as u8
    generated.text.len += n
    let slots: ptr<i64> = buffer_data(&generated.slots)
    slots[slot] = entries + 1
    return 0

unsafe fn web_cascade_generated(sheet: ptr<BrowserStyleSheet>, state: ptr<WebDeclarations>, hit: ptr<WebPseudoMatch>, count: i64, parsed: ptr<WebValue>, parent: ptr<BrowserStyle>, generated: ptr<WebGenerated>, attrs: ptr<HtmlAttribute>, html_size: i64, height: i64, root: ptr<i64>) -> i64:
    let rules: ptr<CssRule> = buffer_data(&sheet.rules)
    let declarations: ptr<CssDeclaration> = buffer_data(&sheet.declarations)
    let source: string = sheet.source.data as ptr<char> as string
    let vars: ptr<WebVars> = state.vars
    let inherited: i64 = buffer_len(&vars.entries)
    let prior_first: i64 = vars.first
    let prior_end: i64 = vars.end
    for kind in WEB_BEFORE..WEB_AFTER + 1:
        vars.first = inherited
        vars.end = -1
        vars.candidates.storage.len = 0
        state.pending.storage.len = 0
        state.candidates.storage.len = 0
        for field in 0..WEB_WINNERS: state.style[field] = WebWinner(0, 0, 0)
        let has_content: bool = false
        for r in 0..count:
            let specificity: i64 = hit[r].before
            if kind == WEB_AFTER: specificity = hit[r].after
            if specificity < 0: continue
            let index: i64 = hit[r].rule
            let rule: ptr<CssRule> = &rules[index]
            for d in rule.declaration_start..rule.declaration_start + rule.declaration_count:
                let field: i64 = parsed[d].field
                if field == -1 or (field >= WEB_ANIMATION_BASE and field <= WEB_ANIMATION_ALL) or (field >= WEB_TRANSITION_BASE and field <= WEB_TRANSITION_ALL): continue
                # shortcut: pseudo-elements follow their owner's transform until they have reference boxes.
                if field == WEB_TRANSFORM_PROPERTY or field == WEB_TRANSFORM_ORIGIN_PROPERTY: continue
                let priority: i64 = web_rule_rank(rule.layer_order, specificity, declarations[d].important, index >= sheet.defaults, d)
                if field == WEB_CONTENT:
                    has_content = true
                    let content: WebValue = parsed[d]
                    if content.values[0] == 0: content.values[0] = d + 1
                    if web_submit_value(state, &content, priority) < 0: return -12
                else:
                    let collected: i64 = web_collect_value(state, source, &declarations[d], &parsed[d], priority)
                    if collected < 0: return collected
        if has_content:
            let style: BrowserStyle
            web_inherited(&style, parent)
            let input: WebContentValue
            input.source = source
            input.declarations = declarations
            let finished: i64 = web_finish_values(state, &sheet.viewport_units, &input)
            if finished < 0: return finished
            let math: WebMathView = WebMathView(buffer_data(state.math), buffer_len(state.math), state.layout.viewport_width, height)
            web_apply(&style, parent, state.style, &math, root, false)
            style.paint_color_inherited = state.style[0].rank == 0 or state.style[0].value == WEB_VALUE_INHERIT or state.style[0].value == WEB_VALUE_UNSET
            style.paint_background_inherited = state.style[1].rank > 0 and state.style[1].value == WEB_VALUE_INHERIT
            let content: i64 = state.style[WEB_WIN_CONTENT].value
            if content > 0:
                let stored: i64 = web_finish_generated(state, &input, &declarations[content - 1], &style, generated, attrs, html_size, state.node * 2 + kind - 1)
                if stored < 0: return stored
        state.candidates.storage.len = 0
        # Pseudo-local variables do not leak into the next pseudo or real descendants.
        web_var_pop(vars, inherited)
    vars.first = prior_first
    vars.end = prior_end
    return 0

unsafe fn web_generated_origin(source: string, node: ptr<HtmlNode>) -> bool:
    if node.name_start < 0: return true
    if not node.foreign and html_void_name(html_node_name(source, node), node.name_length, not node.xml): return false
    return not html_node_name_in(source, node, "video audio iframe object canvas textarea select svg math")

unsafe fn browser_visual_styles(sheet: ptr<BrowserStyleSheet>, layout: ptr<CssLayoutContext>, attributes: ptr<HtmlAttribute>, styles: ptr<BrowserStyle>, height: i64, transfer: ptr<HttpTransfer>, math: ptr<Buffer<WebMathNode>>, generated: ptr<WebGenerated>) -> i64:
    let rules: ptr<CssRule> = buffer_data(&sheet.rules)
    let selectors: ptr<CssSelector> = buffer_data(&sheet.selectors)
    let declarations: ptr<CssDeclaration> = buffer_data(&sheet.declarations)
    let source: string = sheet.source.data as ptr<char> as string
    let ranks: [1025]i64
    let media: [4096]i8  # CSS_MEDIA_LIMIT
    css_media_evaluate(&sheet.media, &media[0], layout.viewport_width, height)
    css_rank_layers(source as ptr<char>, &sheet.layers, &media[0], rules, sheet.counts.rule_count, &ranks[0])
    let animation_names: WebAnimationNames = WebAnimationNames(source as ptr<char>, buffer_data(&sheet.keyframes), buffer_len(&sheet.keyframes), &media[0], &ranks[0])
    let html_size: i64 = __volt_strlen(layout.html_source)
    let values: Buffer<WebValue>
    let matches: Buffer<WebSelector>
    let siblings: Buffer<CssSiblingOrder>
    let vars: WebVars
    vars.page_work = WEB_VAR_WORK
    let pending: Buffer<WebPending>
    let candidates: Buffer<WebCascadeValue>
    defer buffer_free(&values)
    defer buffer_free(&matches)
    defer buffer_free(&siblings)
    defer buffer_free(&vars.entries)
    defer buffer_free(&vars.candidates)
    defer bytes_free(&vars.bytes)
    defer buffer_free(&pending)
    defer buffer_free(&candidates)
    if buffer_reserve(&values, sheet.counts.declaration_count) < 0 or buffer_reserve(&matches, sheet.counts.selector_count) < 0: return -12
    let parsed: ptr<WebValue> = buffer_data(&values)
    math.storage.len = 0
    let i: i64 = 0
    let has_content: bool = false
    while i < sheet.counts.declaration_count:
        web_preflight_value(source, &declarations[i], &parsed[i], math)
        if parsed[i].field == WEB_CONTENT: has_content = true
        if not parsed[i].deferred: web_bind_animation_name(&animation_names, source, &parsed[i])
        i += 1
    let preflight: ptr<WebSelector> = buffer_data(&matches)
    let bytes: ptr<char> = source as ptr<char>
    let structural: bool = false
    let has_generated: bool = false
    let invalid_rule: [1024]bool
    i = 0
    while i < sheet.counts.selector_count:
        let selector: ptr<CssSelector> = &selectors[i]
        let at: i64 = selector.start
        let stop: i64 = at + selector.length
        let pseudo: i64 = web_generated_selector(bytes, at, &stop)
        let simple: bool = css_compound_end(bytes, at, stop) == stop
        let score: i64 = css_specificity_range(bytes, at, stop)
        if pseudo < 0 or score < 0 or (stop > at and not css_selector_valid(bytes, at, stop)):
            invalid_rule[selector.owner] = true
        elif pseudo > 0 and not has_content: score = -1  # Valid but nothing can be generated.
        elif pseudo > 0 and score >= 0:
            score += 1
            has_generated = true
        preflight[i] = WebSelector(score, simple, stop - at, pseudo)
        if not structural:
            for j in at..stop:
                if bytes[j] == ':':
                    structural = true
                    break
        i += 1
    generated.slots.storage.len = 0
    generated.entries.storage.len = 0
    generated.text.len = 0
    if has_generated:
        if buffer_reserve(&generated.slots, layout.node_count * 2) < 0: return -12
        let slots: ptr<i64> = buffer_data(&generated.slots)
        generated.slots.storage.len = layout.node_count * 2 * sizeof(i64)
        for j in 0..layout.node_count * 2: slots[j] = 0
    let order: ptr<CssSiblingOrder> = 0 as ptr<CssSiblingOrder>
    if structural:
        if buffer_reserve(&siblings, layout.node_count) < 0: return -12
        order = buffer_data(&siblings)
        let indexed: i64 = web_index_siblings(layout, order)
        if indexed < 0: return indexed
    let hit: [1024]WebPseudoMatch
    i = 0
    let root: i64 = 16
    while i < layout.node_count:
        if transfer != (0 as ptr<HttpTransfer>) and i % 64 == 0:
            let remaining: i64 = http_transfer_remaining(transfer)
            if remaining < 0: return remaining
        let style: BrowserStyle
        let parent: ptr<BrowserStyle> = 0 as ptr<BrowserStyle>
        if i > 0: parent = &styles[layout.nodes[i].parent]
        web_inherited(&style, parent)
        if layout.nodes[i].kind == HTML_ELEMENT:
            web_var_begin(&vars, i)
            pending.storage.len = 0
            candidates.storage.len = 0
            let winners: [124]WebWinner  # WEB_WINNERS; VOLT array lengths are literals.
            let inline: [4097]char
            let inline_length: i64 = 0
            if not sheet.block_inline:
                let index: i64 = css_find_html_attribute(layout.html_source, &layout.nodes[i], attributes, "style")
                if index >= 0 and attributes[index].has_value:
                    let attr: ptr<HtmlAttribute> = &attributes[index]
                    inline_length = html_decode_attribute_range(layout.html_source as ptr<char>, html_size, attr, &inline[0], 4097)
            let record: bool = sheet.has_rollback or web_has_rollback(&inline[0], inline_length)
            let handled: WebDeclarations = WebDeclarations(&winners[0], &vars, &pending, layout, i, math, &animation_names, &candidates, record, 0 as ptr<WebRollback>)
            let count: i64 = 0
            let r: i64 = 0
            if layout.nodes[i].foreign: r = sheet.defaults
            while r < sheet.counts.rule_count:
                let rule: ptr<CssRule> = &rules[r]
                let index: i64 = r
                r += 1
                if invalid_rule[index] or not css_media_matches(&media[0], rule.media): continue
                let specificity: [3]i64
                for k in 0..3: specificity[k] = -1
                let s: i64 = rule.selector_start
                while s < rule.selector_start + rule.selector_count:
                    if preflight[s].specificity < 0:
                        s += 1
                        continue
                    let selector: CssSelector = selectors[s]
                    selector.length = preflight[s].length
                    let match_style: bool = false
                    let match_context: CssMatchContext = CssMatchContext(source, &selector, layout.html_source, layout.nodes, attributes, layout.node_count, i, order)
                    if selector.length == 0: match_style = preflight[s].pseudo > 0
                    elif preflight[s].compound:
                        match_style = css_match_compound(source, selector.start, selector.length, layout.html_source, &layout.nodes[i], attributes, &match_context)
                    else:
                        match_style = css_selector_matches_tree_range(&match_context, sheet.source.len)
                    if match_style:
                        let kind: i64 = preflight[s].pseudo
                        specificity[kind] = max(specificity[kind], preflight[s].specificity)
                    s += 1
                if specificity[WEB_BEFORE] >= 0 or specificity[WEB_AFTER] >= 0:
                    hit[count] = WebPseudoMatch(index, specificity[WEB_BEFORE], specificity[WEB_AFTER])
                    count += 1
                if specificity[0] >= 0:
                    let d: i64 = rule.declaration_start
                    while d < rule.declaration_start + rule.declaration_count:
                        if parsed[d].field != -1:
                            let rank: i64 = web_rule_rank(rule.layer_order, specificity[0], declarations[d].important, index >= sheet.defaults, d)
                            let collected: i64 = web_collect_value(&handled, source, &declarations[d], &parsed[d], rank)
                            if collected < 0: return collected
                        d += 1
            if inline_length > 0:
                let collected: i64 = web_inline_style(&handled, &inline[0], inline_length, &sheet.viewport_units)
                if collected < 0: return collected
            if buffer_len(&vars.entries) > vars.first or buffer_len(&pending) > 0 or record:
                let finished: i64 = web_finish_values(&handled, &sheet.viewport_units, 0 as ptr<WebContentValue>)
                if finished < 0: return finished
            let view: WebMathView = WebMathView(buffer_data(math), buffer_len(math), layout.viewport_width, height)
            web_apply(&style, parent, &winners[0], &view, &root, layout.nodes[i].parent == 0)
            web_apply_transform(&style, parent, &winners[WEB_WIN_TRANSFORM], root)
            web_apply_animation(&style, parent, &winners[WEB_WIN_ANIMATION], &winners[0])
            web_apply_transition(&style, parent, &winners[WEB_WIN_TRANSITION])
            if style.display == WEB_BOXLESS:
                if layout.nodes[i].parent == 0: style.display = WEB_BLOCK
                elif layout.nodes[i].foreign or html_node_name_in(layout.html_source, &layout.nodes[i], "br wbr meter progress canvas embed object audio iframe img video frame frameset input textarea select svg math"):
                    style.display = 0
            if html_name_equal(layout.html_source, &layout.nodes[i], "script") or html_name_equal(layout.html_source, &layout.nodes[i], "style") or html_name_equal(layout.html_source, &layout.nodes[i], "template"):
                style.display = 0
            if style.display != 0 and style.display != WEB_BOXLESS and style.clipped and web_out_of_flow(style.position): style.clip_owner = i
            # Generated flex, grid and table items need their own item algorithms.
            if count > 0 and buffer_len(&generated.entries) < WEB_GENERATED_BOX_LIMIT and (style.display == WEB_INLINE or style.display == WEB_BLOCK or style.display == WEB_FLOW_ROOT or style.display == WEB_BOXLESS or style.display == WEB_TABLE_CELL) and web_generated_origin(layout.html_source, &layout.nodes[i]):
                let generated_status: i64 = web_cascade_generated(sheet, &handled, &hit[0], count, parsed, &style, generated, attributes, html_size, height, &root)
                if generated_status < 0: return generated_status
        styles[i] = style
        i += 1
    return 0

unsafe fn browser_media_changed(sheet: ptr<BrowserStyleSheet>, old_width: i64, old_height: i64, width: i64, height: i64) -> bool:
    if buffer_len(&sheet.media) == 0 or (width == old_width and height == old_height): return false
    let old: [4096]i8  # CSS_MEDIA_LIMIT
    let next: [4096]i8
    css_media_evaluate(&sheet.media, &old[0], old_width, old_height)
    css_media_evaluate(&sheet.media, &next[0], width, height)
    let keyframes: ptr<WebKeyframes> = buffer_data(&sheet.keyframes)
    for k in 0..buffer_len(&sheet.keyframes):
        let query: i64 = keyframes[k].media
        if max(0, css_media_state(&old[0], query)) != max(0, css_media_state(&next[0], query)): return true
    let rules: ptr<CssRule> = buffer_data(&sheet.rules)
    let i: i64 = 0
    while i < sheet.counts.rule_count:
        let query: i64 = rules[i].media
        if max(0, css_media_state(&old[0], query)) != max(0, css_media_state(&next[0], query)): return true
        i += 1
    let layers: ptr<CssLayer> = buffer_data(&sheet.layers)
    for j in 0..buffer_len(&sheet.layers):
        let query: i64 = layers[j].media
        if max(0, css_media_state(&old[0], query)) != max(0, css_media_state(&next[0], query)): return true
    return false
