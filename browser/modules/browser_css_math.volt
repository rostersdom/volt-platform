use css

const WEB_MATH_LENGTH: i64 = 10000000
const WEB_MATH_BIND: i64 = 65536
const WEB_MATH_STRIDE: i64 = 131072
const WEB_MATH_NODES: i64 = 65536
const WEB_MATH_LIMIT: f64 = 1000000000000.0

# A length handle stores a node index, a percentage bit and two bound font sizes.
# All handles fit below the Grid track encoding's WEB_TRACK_SCALE.
const WEB_MATH_PX: i64 = 1
const WEB_MATH_PC: i64 = 2
const WEB_MATH_EM: i64 = 3
const WEB_MATH_REM: i64 = 4
const WEB_MATH_VW: i64 = 5
const WEB_MATH_VH: i64 = 6
const WEB_MATH_ADD: i64 = 7
const WEB_MATH_SUB: i64 = 8
const WEB_MATH_SCALE: i64 = 9
const WEB_MATH_MIN: i64 = 10
const WEB_MATH_MAX: i64 = 11
const WEB_MATH_VMIN: i64 = 12
const WEB_MATH_VMAX: i64 = 13
# Transform steps share the same bounded arena without being length handles themselves.
const WEB_TRANSFORM_TRANSLATE: i64 = 14
const WEB_TRANSFORM_SCALE: i64 = 15
const WEB_TRANSFORM_ROTATE: i64 = 16
const WEB_MATH_OPEN_BOUND: i64 = 5

struct WebMathNode:
    operation: i64
    left: i64
    right: i64
    number: f64

struct WebMathValue:
    kind: i64
    node: i64
    number: f64

struct WebMathParser:
    text: ptr<char>
    at: i64
    end: i64
    depth: i64
    steps: i64
    first: i64
    nodes: ptr<Buffer<WebMathNode>>

struct WebMathView:
    nodes: ptr<WebMathNode>
    count: i64
    width: i64
    height: i64

struct WebMathBasis:
    available: i64
    font: i64
    root: i64

fn web_math_invalid() -> WebMathValue:
    return WebMathValue(0, -1, 0.0)

fn web_math_number(number: f64) -> WebMathValue:
    if number < 0.0 - WEB_MATH_LIMIT or number > WEB_MATH_LIMIT: return web_math_invalid()
    return WebMathValue(1, -1, number)

unsafe fn web_math_function(p: ptr<char>, start: i64, end: i64) -> i64:
    if end - start >= 5 and css_range_equal(p as string, start, 5, "calc("): return 1
    if end - start >= 4 and css_range_equal(p as string, start, 4, "min("): return 2
    if end - start >= 4 and css_range_equal(p as string, start, 4, "max("): return 3
    if end - start >= 6 and css_range_equal(p as string, start, 6, "clamp("): return 4
    return 0

unsafe fn web_math_emit(parser: ptr<WebMathParser>, kind: i64, node: WebMathNode) -> WebMathValue:
    let at: i64 = buffer_len(parser.nodes)
    if at >= WEB_MATH_NODES or at - parser.first >= 64: return web_math_invalid()
    if buffer_push(parser.nodes, node) < 0: return web_math_invalid()
    return WebMathValue(kind, at, 0.0)

unsafe fn web_math_digit(p: ptr<char>, at: i64, end: i64) -> bool:
    return at < end and p[at] >= '0' and p[at] <= '9'

unsafe fn web_math_read_number(parser: ptr<WebMathParser>) -> WebMathValue:
    let p: ptr<char> = parser.text
    let i: i64 = parser.at
    let end: i64 = parser.end
    let negative: bool = i < end and p[i] == '-'
    if i < end and (negative or p[i] == '+'): i += 1
    let digits: i64 = 0
    let number: f64 = 0.0
    while web_math_digit(p, i, end):
        number = number * 10.0 + ((p[i] as i64 - 48) as f64)
        if number > WEB_MATH_LIMIT: return web_math_invalid()
        digits += 1
        i += 1
    if i < end and p[i] == '.' and web_math_digit(p, i + 1, end):
        i += 1
        let place: f64 = 0.1
        while web_math_digit(p, i, end):
            number += ((p[i] as i64 - 48) as f64) * place
            place *= 0.1
            digits += 1
            i += 1
    if digits == 0: return web_math_invalid()
    if i < end and (p[i] == 'e' or p[i] == 'E'):
        let next: i64 = i + 1
        let down: bool = next < end and p[next] == '-'
        if next < end and (down or p[next] == '+'): next += 1
        if web_math_digit(p, next, end):
            let exponent: i64 = 0
            while web_math_digit(p, next, end):
                exponent = min(41, exponent * 10 + p[next] as i64 - 48)
                next += 1
            if number != 0.0:
                if exponent > 40: return web_math_invalid()
                for power in 0..exponent:
                    if down: number *= 0.1
                    else: number *= 10.0
            i = next
    if negative: number = 0.0 - number
    parser.at = i
    return web_math_number(number)

# For clamped properties, a well-formed literal may exceed the expression arena's range.
unsafe fn web_math_read_wide_literal(parser: ptr<WebMathParser>) -> WebMathValue:
    let p: ptr<char> = parser.text
    let i: i64 = parser.at
    let end: i64 = parser.end
    let negative: bool = i < end and p[i] == '-'
    if i < end and (negative or p[i] == '+'): i += 1
    let fraction: bool = false
    let digits: i64 = 0
    let whole: i64 = 0
    let leading: i64 = 0
    let kept: i64 = 0
    let mantissa: f64 = 0.0
    while i < end:
        if not fraction and p[i] == '.' and web_math_digit(p, i + 1, end):
            fraction = true
        elif web_math_digit(p, i, end):
            let digit: i64 = p[i] as i64 - 48
            if not fraction: whole += 1
            digits += 1
            if kept == 0 and digit == 0: leading += 1
            elif kept < 16:
                kept += 1
                mantissa = mantissa * 10.0 + (digit as f64)
        else: break
        i += 1
    if digits == 0: return web_math_invalid()
    let power: i64 = whole - leading - kept
    if i < end and (p[i] == 'e' or p[i] == 'E'):
        let next: i64 = i + 1
        let down: bool = next < end and p[next] == '-'
        if next < end and (down or p[next] == '+'): next += 1
        if web_math_digit(p, next, end):
            let exponent: i64 = 0
            while web_math_digit(p, next, end):
                exponent = min(digits + 350, exponent * 10 + p[next] as i64 - 48)
                next += 1
            if down: power -= exponent
            else: power += exponent
            i = next
    parser.at = i
    if mantissa == 0.0 or power < -332: return WebMathValue(1, -1, 0.0)
    if power > 12: mantissa = WEB_MATH_LIMIT
    elif power < 0:
        for step in 0..0 - power: mantissa /= 10.0
    else:
        for step in 0..power: mantissa *= 10.0
    if negative: mantissa = 0.0 - mantissa
    return WebMathValue(1, -1, mantissa)

unsafe fn web_math_literal(parser: ptr<WebMathParser>) -> WebMathValue:
    let value: WebMathValue = web_math_read_number(parser)
    if value.kind == 0: return value
    let p: ptr<char> = parser.text
    let end: i64 = parser.end
    let i: i64 = parser.at
    let unit: i64 = i
    if i < end and p[i] == '%': i += 1
    else:
        while i < end and css_ident_byte(p[i]): i += 1
    parser.at = i
    if unit == i: return value
    let name: string = p as string
    let op: i64 = 0
    let ratio: CssUnitRatio = css_absolute_unit(name, unit, i - unit)
    if ratio.numerator != 0:
        op = WEB_MATH_PX
        value.number = value.number * (ratio.numerator as f64) / (ratio.denominator as f64)
    elif css_range_equal(name, unit, i - unit, "%"): op = WEB_MATH_PC
    elif css_range_equal(name, unit, i - unit, "em"): op = WEB_MATH_EM
    elif css_range_equal(name, unit, i - unit, "rem"): op = WEB_MATH_REM
    elif css_range_equal(name, unit, i - unit, "vw"): op = WEB_MATH_VW
    elif css_range_equal(name, unit, i - unit, "vh"): op = WEB_MATH_VH
    elif css_range_equal(name, unit, i - unit, "vmin"): op = WEB_MATH_VMIN
    elif css_range_equal(name, unit, i - unit, "vmax"): op = WEB_MATH_VMAX
    if op == 0: return web_math_invalid()
    let kind: i64 = 2
    if op == WEB_MATH_PC: kind = 3
    return web_math_emit(parser, kind, WebMathNode(op, -1, -1, value.number))

unsafe fn web_math_pair(parser: ptr<WebMathParser>, a: WebMathValue, b: WebMathValue, op: i64) -> WebMathValue:
    if a.kind == 0 or b.kind == 0: return web_math_invalid()
    if a.kind == 1 or b.kind == 1:
        if a.kind != b.kind: return web_math_invalid()
        if op == WEB_MATH_ADD: return web_math_number(a.number + b.number)
        if op == WEB_MATH_SUB: return web_math_number(a.number - b.number)
        if op == WEB_MATH_MIN: return web_math_number(min(a.number, b.number))
        return web_math_number(max(a.number, b.number))
    let kind: i64 = a.kind
    if a.kind != b.kind: kind = 4
    return web_math_emit(parser, kind, WebMathNode(op, a.node, b.node, 0.0))

unsafe fn web_math_argument(parser: ptr<WebMathParser>) -> WebMathValue:
    let at: i64 = css_trivia(parser.text, parser.at, parser.end)
    if at < 0 or at == parser.end or parser.text[at] != ',': return web_math_invalid()
    parser.at = at + 1
    return web_math_sum(parser)

unsafe fn web_math_bound(parser: ptr<WebMathParser>) -> WebMathValue:
    let p: ptr<char> = parser.text
    let first: i64 = css_trivia(p, parser.at, parser.end)
    if first >= 0 and parser.end - first >= 4 and css_range_equal(p as string, first, 4, "none"):
        let next: i64 = css_trivia(p, first + 4, parser.end)
        if next >= 0 and next < parser.end and (p[next] == ',' or p[next] == ')'):
            parser.at = next
            return WebMathValue(WEB_MATH_OPEN_BOUND, -1, 0.0)
    return web_math_sum(parser)

unsafe fn web_math_primary(parser: ptr<WebMathParser>) -> WebMathValue:
    let p: ptr<char> = parser.text
    let at: i64 = css_trivia(p, parser.at, parser.end)
    if at < 0 or at == parser.end or parser.depth >= 16 or parser.steps >= 128: return web_math_invalid()
    parser.steps += 1
    parser.at = at
    let function: i64 = web_math_function(p, at, parser.end)
    if function == 0 and p[at] != '(': return web_math_literal(parser)
    parser.at += 1
    if function == 1: parser.at += 4
    elif function == 2 or function == 3: parser.at += 3
    elif function == 4: parser.at += 5
    parser.depth += 1
    let value: WebMathValue
    if function == 4:
        let lower: WebMathValue = web_math_bound(parser)
        value = web_math_argument(parser)
        let comma: i64 = css_trivia(p, parser.at, parser.end)
        if comma < 0 or comma == parser.end or p[comma] != ',':
            value = web_math_invalid()
        else:
            parser.at = comma + 1
            let upper: WebMathValue = web_math_bound(parser)
            if upper.kind != WEB_MATH_OPEN_BOUND: value = web_math_pair(parser, value, upper, WEB_MATH_MIN)
            if lower.kind != WEB_MATH_OPEN_BOUND: value = web_math_pair(parser, lower, value, WEB_MATH_MAX)
    else: value = web_math_sum(parser)
    if function == 2 or function == 3:
        let op: i64 = WEB_MATH_MIN
        if function == 3: op = WEB_MATH_MAX
        while value.kind > 0:
            let comma: i64 = css_trivia(p, parser.at, parser.end)
            if comma < 0 or comma == parser.end or p[comma] != ',': break
            let right: WebMathValue = web_math_argument(parser)
            value = web_math_pair(parser, value, right, op)
    parser.depth -= 1
    let close: i64 = css_trivia(p, parser.at, parser.end)
    if value.kind == 0 or close < 0 or close == parser.end or p[close] != ')': return web_math_invalid()
    parser.at = close + 1
    return value

unsafe fn web_math_product(parser: ptr<WebMathParser>) -> WebMathValue:
    let a: WebMathValue = web_math_primary(parser)
    while a.kind > 0:
        let at: i64 = css_trivia(parser.text, parser.at, parser.end)
        if at < 0: return web_math_invalid()
        if at == parser.end: break
        let op: char = parser.text[at]
        if op != '*' and op != '/': break
        parser.at = at + 1
        let b: WebMathValue = web_math_primary(parser)
        if b.kind == 0: return b
        if op == '/':
            if b.kind != 1 or b.number == 0.0: return web_math_invalid()
            if a.kind == 1: a = web_math_number(a.number / b.number)
            else:
                let scale: WebMathValue = web_math_number(1.0 / b.number)
                if scale.kind == 0: return scale
                a = web_math_emit(parser, a.kind, WebMathNode(WEB_MATH_SCALE, a.node, -1, scale.number))
        elif a.kind == 1 and b.kind == 1: a = web_math_number(a.number * b.number)
        elif a.kind == 1: a = web_math_emit(parser, b.kind, WebMathNode(WEB_MATH_SCALE, b.node, -1, a.number))
        elif b.kind == 1: a = web_math_emit(parser, a.kind, WebMathNode(WEB_MATH_SCALE, a.node, -1, b.number))
        else: return web_math_invalid()
    return a

unsafe fn web_math_space(p: ptr<char>, start: i64, end: i64) -> bool:
    while start < end:
        if css_space(p[start]): return true
        if css_skip_comment(p, &start, end) <= 0: return false
    return false

unsafe fn web_math_sum(parser: ptr<WebMathParser>) -> WebMathValue:
    let p: ptr<char> = parser.text
    let a: WebMathValue = web_math_product(parser)
    while a.kind > 0:
        let at: i64 = css_trivia(p, parser.at, parser.end)
        if at < 0: return web_math_invalid()
        if at == parser.end or (p[at] != '+' and p[at] != '-'): break
        let next: i64 = css_trivia(p, at + 1, parser.end)
        if next < 0 or not web_math_space(p, parser.at, at) or not web_math_space(p, at + 1, next): return web_math_invalid()
        let op: i64 = WEB_MATH_ADD
        if p[at] == '-': op = WEB_MATH_SUB
        parser.at = next
        let b: WebMathValue = web_math_product(parser)
        a = web_math_pair(parser, a, b, op)
    return a

unsafe fn web_math_read(nodes: ptr<Buffer<WebMathNode>>, p: ptr<char>, start: i64, end: i64) -> WebMathValue:
    if end - start > 4096 or web_math_function(p, start, end) == 0: return web_math_invalid()
    let saved: i64 = nodes.storage.len
    let parser: WebMathParser = WebMathParser(p, start, end, 0, 0, buffer_len(nodes), nodes)
    let value: WebMathValue = web_math_primary(&parser)
    if value.kind == 0 or css_trivia(p, parser.at, end) != end:
        nodes.storage.len = saved
        return web_math_invalid()
    return value

fn web_math_handle(length: i64) -> bool:
    return length >= WEB_MATH_LENGTH

fn web_math_percentage(length: i64) -> bool:
    return (length - WEB_MATH_LENGTH) % WEB_MATH_STRIDE >= WEB_MATH_BIND

fn web_math_length(value: WebMathValue) -> i64:
    if value.kind < 2: return -2
    let flags: i64 = 0
    if value.kind >= 3: flags = WEB_MATH_BIND
    return WEB_MATH_LENGTH + value.node * WEB_MATH_STRIDE + flags

fn web_math_bind(length: i64, font: i64, root: i64) -> i64:
    if (length - WEB_MATH_LENGTH) % WEB_MATH_BIND != 0: return length
    return length + font * 256 + root

unsafe fn web_math_eval(view: ptr<WebMathView>, index: i64, basis: WebMathBasis) -> f64:
    let node: ptr<WebMathNode> = &view.nodes[index]
    let op: i64 = node.operation
    if op == WEB_MATH_PX: return node.number
    if op == WEB_MATH_PC: return node.number * ((basis.available as f64) / 100.0)
    if op == WEB_MATH_EM: return node.number * (basis.font as f64)
    if op == WEB_MATH_REM: return node.number * (basis.root as f64)
    if op == WEB_MATH_VW: return node.number * ((view.width as f64) / 100.0)
    if op == WEB_MATH_VH: return node.number * ((view.height as f64) / 100.0)
    if op == WEB_MATH_VMIN: return node.number * ((min(view.width, view.height) as f64) / 100.0)
    if op == WEB_MATH_VMAX: return node.number * ((max(view.width, view.height) as f64) / 100.0)
    let a: f64 = web_math_eval(view, node.left, basis)
    if op == WEB_MATH_SCALE: return max(0.0 - WEB_MATH_LIMIT, min(WEB_MATH_LIMIT, a * node.number))
    let b: f64 = web_math_eval(view, node.right, basis)
    if op == WEB_MATH_ADD: return max(0.0 - WEB_MATH_LIMIT, min(WEB_MATH_LIMIT, a + b))
    if op == WEB_MATH_SUB: return max(0.0 - WEB_MATH_LIMIT, min(WEB_MATH_LIMIT, a - b))
    if op == WEB_MATH_MIN: return min(a, b)
    return max(a, b)

unsafe fn web_math_resolved(view: ptr<WebMathView>, length: i64, available: i64) -> f64:
    let id: i64 = (length - WEB_MATH_LENGTH) / WEB_MATH_STRIDE
    if id < 0 or id >= view.count: return 0.0
    let binding: i64 = (length - WEB_MATH_LENGTH) % WEB_MATH_BIND
    return web_math_eval(view, id, WebMathBasis(max(0, available), binding / 256, binding % 256))

fn web_snap_pixels(pixels: f64) -> i64:
    # Equivalent unit conversions can land a few floating-point bits below a half pixel.
    return (clamp(pixels, 0.0, 4096.0) + 0.5 + 0.000000000001) as i64

unsafe fn web_math_pixels(view: ptr<WebMathView>, length: i64, available: i64) -> i64:
    return web_snap_pixels(web_math_resolved(view, length, available))
