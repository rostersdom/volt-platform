use browser_colors
use browser_css_math
use math

const WEB_TRANSFORM_CENTER: i64 = -1
const WEB_TRANSFORM_END: i64 = -2
const WEB_TRANSFORM_STEPS: i64 = 8
const WEB_TRANSFORM_STRIDE: i64 = 16
const WEB_TRANSFORM_VALUE_LIMIT: i64 = 4096
const WEB_TRANSFORM_FACTOR_UNIT: f64 = 1000000000.0
const WEB_TRANSFORM_TURN: f64 = 6.283185307179586

struct WebTransformStyle:
    list: i64
    font: i64
    root: i64
    origin_x: i64
    origin_y: i64

unsafe fn web_transform_length(p: ptr<char>, start: i64, end: i64, math: ptr<Buffer<WebMathNode>>) -> i64:
    if web_math_function(p, start, end) > 0: return web_math_length(web_math_read(math, p, start, end))
    let parser: WebMathParser = WebMathParser(p, start, end, 0, 0, buffer_len(math), math)
    let value: WebMathValue = web_math_literal(&parser)
    if value.kind == 0 or css_trivia(p, parser.at, end) != end: return -2
    if value.kind == 1 and value.number == 0.0: return 0
    return web_math_length(value)

unsafe fn web_transform_step(p: ptr<char>, name: i64, size: i64, start: i64, end: i64, math: ptr<Buffer<WebMathNode>>, step: ptr<WebMathNode>) -> bool:
    let text: string = p as string
    let translate: bool = size >= 9 and css_range_equal(text, name, 9, "translate")
    let scale: bool = size >= 5 and css_range_equal(text, name, 5, "scale")
    let axis: i64 = 0
    if translate or scale:
        let prefix: i64 = 5
        if translate: prefix = 9
        if size == prefix: axis = 2
        elif css_range_equal(text, name + prefix, size - prefix, "x"): axis = 1
        elif css_range_equal(text, name + prefix, size - prefix, "y"): axis = -1
        else: return false
    elif not css_range_equal(text, name, size, "rotate"): return false
    let comma: i64 = start
    if css_find_delimiter(p, &comma, end, ',', ',') < 0 or (comma < end and axis != 2): return false
    let first: i64 = css_trivia(p, start, comma)
    if first < 0 or first == comma: return false
    let second: i64 = end
    if comma < end:
        second = css_trivia(p, comma + 1, end)
        if second < 0 or second == end: return false
    let stop: i64 = css_value_end(p, first, comma)
    if translate:
        let x: i64 = web_transform_length(p, first, stop, math)
        let y: i64 = 0
        if second < end: y = web_transform_length(p, second, css_value_end(p, second, end), math)
        if x < 0 or y < 0: return false
        if axis == -1:
            y = x
            x = 0
        step[0] = WebMathNode(WEB_TRANSFORM_TRANSLATE, x, y, 0.0)
        return true
    let parser: WebMathParser = WebMathParser(p, first, stop, 0, 0, 0, math)
    let value: WebMathValue = web_math_read_number(&parser)
    if value.kind == 0: return false
    if scale:
        if parser.at != stop or abs(value.number) > 64.0: return false
        let x: f64 = value.number
        let y: f64 = value.number
        if second < end:
            parser.at = second
            parser.end = css_value_end(p, second, end)
            let other: WebMathValue = web_math_read_number(&parser)
            if other.kind == 0 or parser.at != parser.end or abs(other.number) > 64.0: return false
            y = other.number
        if axis == 1: y = 1.0
        elif axis == -1: x = 1.0
        step[0] = WebMathNode(WEB_TRANSFORM_SCALE, round(x * WEB_TRANSFORM_FACTOR_UNIT), round(y * WEB_TRANSFORM_FACTOR_UNIT), 0.0)
        return true
    let at: i64 = parser.at
    let turn: f64 = value.number
    if css_range_equal(text, at, stop - at, "deg"): turn /= 360.0
    elif css_range_equal(text, at, stop - at, "grad"): turn /= 400.0
    elif css_range_equal(text, at, stop - at, "rad"): turn /= WEB_TRANSFORM_TURN
    elif not css_range_equal(text, at, stop - at, "turn") and (at != stop or turn != 0.0): return false
    step[0] = WebMathNode(WEB_TRANSFORM_ROTATE, 0, 0, (turn - ((turn as i64) as f64)) * WEB_TRANSFORM_TURN)
    return true

unsafe fn web_transform_read(p: ptr<char>, start: i64, end: i64, math: ptr<Buffer<WebMathNode>>) -> i64:
    if end - start > WEB_TRANSFORM_VALUE_LIMIT: return -1
    if css_range_equal(p as string, start, end - start, "none"): return 0
    let steps: [8]WebMathNode
    let count: i64 = 0
    while start < end:
        if count == WEB_TRANSFORM_STEPS: return -1
        let open: i64 = start
        while open < end and css_ident_byte(p[open]): open += 1
        if open == start or open == end or p[open] != '(': return -1
        let close: i64 = open + 1
        if css_find_delimiter(p, &close, end, ')', ')') < 0 or close == end: return -1
        if not web_transform_step(p, start, open - start, open + 1, close, math, &steps[count]): return -1
        count += 1
        start = css_trivia(p, close + 1, end)
        if start < 0: return -1
    let first: i64 = buffer_len(math)
    if count == 0 or count > WEB_MATH_NODES - first: return -1
    # The cascade rolls this shared immutable arena back on invalid declarations.
    for i in 0..count:
        if buffer_push(math, steps[i]) < 0: return -1
    return first * WEB_TRANSFORM_STRIDE + count

unsafe fn web_transform_origin_part(p: ptr<char>, start: i64, end: i64, out: ptr<i64>, math: ptr<Buffer<WebMathNode>>) -> i64:
    let size: i64 = end - start
    let text: string = p as string
    if css_range_equal(text, start, size, "center"):
        out[0] = WEB_TRANSFORM_CENTER
        return 0
    if css_range_equal(text, start, size, "left") or css_range_equal(text, start, size, "right"):
        out[0] = 0
        if size == 5: out[0] = WEB_TRANSFORM_END
        return 1
    if css_range_equal(text, start, size, "top") or css_range_equal(text, start, size, "bottom"):
        out[0] = 0
        if size == 6: out[0] = WEB_TRANSFORM_END
        return 2
    out[0] = web_transform_length(p, start, end, math)
    if out[0] < 0: return -1
    return 3

unsafe fn web_transform_origin(p: ptr<char>, start: i64, end: i64, out: ptr<i64>, math: ptr<Buffer<WebMathNode>>) -> bool:
    # shortcut: resolve 2D origins only, add the third component with 3D transforms.
    if end - start > WEB_TRANSFORM_VALUE_LIMIT: return false
    let stop: i64 = web_component_end(p, start, end)
    let x: i64 = WEB_TRANSFORM_CENTER
    let y: i64 = WEB_TRANSFORM_CENTER
    let a: i64 = web_transform_origin_part(p, start, css_value_end(p, start, stop), &x, math)
    if a < 0: return false
    let next: i64 = css_trivia(p, stop, end)
    if next < 0: return false
    if next == end:
        if a == 2:
            y = x
            x = WEB_TRANSFORM_CENTER
    else:
        let b: i64 = web_transform_origin_part(p, next, css_value_end(p, next, end), &y, math)
        if b < 0: return false
        if a == 2 or b == 1:
            if a == 1 or b == 2 or a == 3 or b == 3: return false
            let prior: i64 = x
            x = y
            y = prior
    out[0] = x
    out[1] = y
    return true

# Cairo's six-double matrix layout maps local CSS pixels into projected view pixels.
struct WebMatrix:
    xx: f64
    yx: f64
    xy: f64
    yy: f64
    x0: f64
    y0: f64

unsafe extern fn cairo_transform(context: ptr<char>, matrix: ptr<WebMatrix>)
unsafe extern fn cairo_get_matrix(context: ptr<char>, matrix: ptr<WebMatrix>)
unsafe extern fn cairo_set_matrix(context: ptr<char>, matrix: ptr<WebMatrix>)

struct WebTransform:
    matrix: WebMatrix
    owner: i64  # 0: identity path, positive: node that computed the matrix, -1: singular

fn web_matrix_identity() -> WebMatrix:
    return WebMatrix(1.0, 0.0, 0.0, 1.0, 0.0, 0.0)

fn web_matrix_product(a: WebMatrix, b: WebMatrix) -> WebMatrix:
    return WebMatrix(a.xx * b.xx + a.xy * b.yx, a.yx * b.xx + a.yy * b.yx, a.xx * b.xy + a.xy * b.yy, a.yx * b.xy + a.yy * b.yy, a.xx * b.x0 + a.xy * b.y0 + a.x0, a.yx * b.x0 + a.yy * b.y0 + a.y0)

fn web_matrix_determinant(m: WebMatrix) -> f64:
    return m.xx * m.yy - m.xy * m.yx

fn web_matrix_usable(m: WebMatrix) -> bool:
    let scale: f64 = max(max(abs(m.xx), abs(m.yx)), max(abs(m.xy), abs(m.yy)))
    # Do not give Cairo a singular or badly conditioned CTM: its error is sticky.
    return scale <= 16384.0 and abs(web_matrix_determinant(m)) > 0.000000000001 * max(1.0, scale * scale) and abs(m.x0) <= 10000000000.0 and abs(m.y0) <= 10000000000.0

unsafe fn web_transform_pixels(math: ptr<WebMathView>, length: i64, basis: i64) -> f64:
    if length == WEB_TRANSFORM_CENTER: return (basis as f64) / 2.0
    if length == WEB_TRANSFORM_END: return basis as f64
    if length == 0: return 0.0
    return max(-10000000.0, min(10000000.0, web_math_resolved(math, length, basis)))

# Compose around the untransformed, already scroll/position-projected reference box.
unsafe fn web_transform_compose(parent: WebTransform, style: ptr<WebTransformStyle>, rect: BrowserRect, math: ptr<WebMathView>, owner: i64) -> WebTransform:
    if parent.owner < 0 or style.list <= 0: return parent
    let first: i64 = style.list / WEB_TRANSFORM_STRIDE
    let count: i64 = style.list % WEB_TRANSFORM_STRIDE
    if count < 1 or count > WEB_TRANSFORM_STEPS or first > math.count - count: return parent
    let matrix: WebMatrix = web_matrix_identity()
    for i in first..first + count:
        let step: ptr<WebMathNode> = &math.nodes[i]
        if step.operation == WEB_TRANSFORM_TRANSLATE:
            let x: f64 = 0.0
            let y: f64 = 0.0
            if step.left > 0: x = web_transform_pixels(math, web_math_bind(step.left, style.font, style.root), rect.w)
            if step.right > 0: y = web_transform_pixels(math, web_math_bind(step.right, style.font, style.root), rect.h)
            matrix.x0 += matrix.xx * x + matrix.xy * y
            matrix.y0 += matrix.yx * x + matrix.yy * y
        elif step.operation == WEB_TRANSFORM_SCALE:
            let x: f64 = (step.left as f64) / WEB_TRANSFORM_FACTOR_UNIT
            let y: f64 = (step.right as f64) / WEB_TRANSFORM_FACTOR_UNIT
            matrix = web_matrix_product(matrix, WebMatrix(x, 0.0, 0.0, y, 0.0, 0.0))
        elif step.operation == WEB_TRANSFORM_ROTATE:
            let c: f64 = cos(step.number)
            let s: f64 = sin(step.number)
            if abs(c) < 0.000000000000001: c = 0.0
            if abs(s) < 0.000000000000001: s = 0.0
            matrix = web_matrix_product(matrix, WebMatrix(c, s, 0.0 - s, c, 0.0, 0.0))
    let x: f64 = (rect.x as f64) + web_transform_pixels(math, style.origin_x, rect.w)
    let y: f64 = (rect.y as f64) + web_transform_pixels(math, style.origin_y, rect.h)
    matrix.x0 += x - matrix.xx * x - matrix.xy * y
    matrix.y0 += y - matrix.yx * x - matrix.yy * y
    if parent.owner > 0: matrix = web_matrix_product(parent.matrix, matrix)
    if not web_matrix_usable(matrix): return WebTransform(matrix, -1)
    return WebTransform(matrix, owner)

struct WebPoint:
    x: f64
    y: f64

unsafe fn web_transform_unproject(transform: ptr<WebTransform>, point: WebPoint) -> WebPoint:
    if transform.owner == 0: return point
    let m: WebMatrix = transform.matrix
    let x: f64 = point.x - m.x0
    let y: f64 = point.y - m.y0
    let det: f64 = web_matrix_determinant(m)
    return WebPoint((m.yy * x - m.xy * y) / det, (m.xx * y - m.yx * x) / det)
