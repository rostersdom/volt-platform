use html
use utf8
use buffer
use css_language

# Bounded CSS rule parser and simple selector matcher for the staged VOLT browser engine.
const CSS_FRAGMENT_LIMIT: i64 = 262144
const CSS_STYLESHEET_LIMIT: i64 = 65536
const CSS_LAYER_LIMIT: i64 = 1024
const CSS_LAYER_DEPTH: i64 = 8
const CSS_SPECIFICITY_STRIDE: i64 = 1000000000
const CSS_CASCADE_TIER_STRIDE: i64 = (CSS_LAYER_LIMIT + 2) * CSS_SPECIFICITY_STRIDE

struct CssRule:
    selector_start: i64
    selector_count: i64
    declaration_start: i64
    declaration_count: i64
    media: i64
    layer: i64  # One-based declaration event; 0 means unlayered.
    layer_order: i64

struct CssSelector:
    owner: i64
    start: i64
    length: i64

struct CssDeclaration:
    owner: i64
    property_start: i64
    property_length: i64
    value_start: i64
    value_length: i64
    important: bool

struct CssBuffers:
    rules: ptr<CssRule>
    rule_capacity: i64
    selectors: ptr<CssSelector>
    selector_capacity: i64
    declarations: ptr<CssDeclaration>
    declaration_capacity: i64

struct CssMatchContext:
    css_source: string
    selector: ptr<CssSelector>
    html_source: string
    nodes: ptr<HtmlNode>
    attributes: ptr<HtmlAttribute>
    node_count: i64
    node_index: i64
    sibling_order: ptr<CssSiblingOrder>

struct CssSiblingOrder:
    index: i64
    previous_type: i64
    type_index: i64
    type_reverse: i64

struct CssCascadeContext:
    css_source: string
    rules: ptr<CssRule>
    rule_count: i64
    selectors: ptr<CssSelector>
    selector_count: i64
    declarations: ptr<CssDeclaration>
    declaration_count: i64
    html_source: string
    nodes: ptr<HtmlNode>
    attributes: ptr<HtmlAttribute>
    node_count: i64
    node_index: i64

struct CssComputedStyle:
    color: i64
    background: i64
    margin: i64
    display: i64

struct CssResolvedStyle:
    color_rgb: i64
    background_rgb: i64
    margin_px: i64
    display: i64

struct CssLayoutBox:
    x: i64
    y: i64
    width: i64
    height: i64
    hidden: bool

struct CssImageEdges:
    top: i16
    right: i16
    bottom: i16
    left: i16

struct CssFlowFragment:
    node_index: i64
    byte_start: i64
    byte_length: i64
    x: i64
    y: i64
    color_rgb: i64
    clip_x: i64
    clip_y: i64
    clip_width: i64
    clip_height: i64
    advance: i64
    line_height: i64
    baseline: i64
    pseudo: i64
    paint_after: i64
    image_edges: CssImageEdges  # Insets of an inline image's content in its border-box fragment.

# Generated text belongs to its originating element even when it paints after descendants.
unsafe fn css_fragment_paint_node(fragment: ptr<CssFlowFragment>) -> i64:
    if fragment.paint_after > 0: return fragment.paint_after
    return fragment.node_index

struct CssFlowCursor:
    origin_x: i64
    origin_y: i64
    width: i64
    x: i64
    y: i64
    line_height: i64
    pending_space: bool
    occupied: bool

struct CssLayoutContext:
    nodes: ptr<HtmlNode>
    node_count: i64
    styles: ptr<CssResolvedStyle>
    style_count: i64
    viewport_width: i64
    boxes: ptr<CssLayoutBox>
    box_capacity: i64
    fragments: ptr<CssFlowFragment>
    fragment_capacity: i64
    fragment_count: i64
    text_bytes: ptr<char>
    text_capacity: i64
    text_length: i64
    html_source: string
    flow_enabled: bool

struct CssDocumentContext:
    cascade: ptr<CssCascadeContext>
    styles: ptr<CssResolvedStyle>
    style_capacity: i64
    layout: ptr<CssLayoutContext>

struct CssSelectorPart:
    start: i64
    length: i64
    relation: char

unsafe fn css_space(c: char) -> bool:
    return c == ' ' or c == '\t' or c == '\n' or c == '\r'

unsafe fn css_skip_space(p: ptr<char>, at: ptr<i64>, end: i64):
    while at[0] < end and css_space(p[at[0]]): at[0] += 1

unsafe fn css_skip_comment(p: ptr<char>, at: ptr<i64>, end: i64) -> i64:
    if at[0] + 1 >= end or p[at[0]] != '/' or p[at[0] + 1] != '*': return 0
    at[0] += 2
    while at[0] + 1 < end and not (p[at[0]] == '*' and p[at[0] + 1] == '/'):
        at[0] += 1
    if at[0] + 1 >= end: return -22
    at[0] += 2
    return 1

unsafe fn css_trivia(p: ptr<char>, at: i64, end: i64) -> i64:
    while at < end:
        css_skip_space(p, &at, end)
        let status: i64 = css_skip_comment(p, &at, end)
        if status < 0: return -1
        if status == 0: break
    return at

unsafe fn css_trim_end(p: ptr<char>, start: i64, end: i64) -> i64:
    let result: i64 = end
    while result > start and css_space(p[result - 1]): result -= 1
    return result

unsafe fn css_trim_start(p: ptr<char>, start: i64, end: i64) -> i64:
    let result: i64 = start
    while result < end and css_space(p[result]): result += 1
    return result

unsafe fn css_value_end(p: ptr<char>, start: i64, end: i64) -> i64:
    end = css_trim_end(p, start, end)
    if end - start < 2 or p[end - 2] != '*' or p[end - 1] != '/': return end
    let at: i64 = start
    let last: i64 = start
    let quote: char = '\0'
    while at < end:
        let c: char = p[at]
        if c == '\\': at = min(end, at + 2)
        elif quote != '\0':
            if c == quote: quote = '\0'
            at += 1
        elif c == '\'' or c == '"':
            quote = c
            at += 1
        elif css_space(c):
            at += 1
            continue
        else:
            let comment: i64 = css_skip_comment(p, &at, end)
            if comment < 0: return end
            if comment > 0: continue
            at += 1
        last = at
    return last

unsafe fn css_important_start(p: ptr<char>, start: i64, end: i64) -> i64:
    if end - start < 10 or not css_range_equal(p as string, end - 9, 9, "important"): return end
    let bang: i64 = start
    if css_find_delimiter(p, &bang, end, '!', '!') < 0 or bang == end: return end
    if css_trivia(p, bang + 1, end) != end - 9: return end
    return css_value_end(p, start, bang)

struct CssSelectorBuffers:
    selectors: ptr<CssSelector>
    used: ptr<i64>
    capacity: i64

unsafe fn css_selector_split(p: ptr<char>, start: i64, end: i64, owner: i64, buffers: ptr<CssSelectorBuffers>) -> i64:
    let part_start: i64 = start
    while part_start <= end:
        let at: i64 = part_start
        let boundary: i64 = css_find_delimiter(p, &at, end, ',', ',')
        if boundary < 0: return boundary
        let left: i64 = css_trivia(p, part_start, boundary)
        if left < 0: return -22
        let right: i64 = css_value_end(p, left, boundary)
        if right == left: return -22
        if buffers.used[0] >= buffers.capacity: return -7
        buffers.selectors[buffers.used[0]] = CssSelector(owner, left, right - left)
        buffers.used[0] += 1
        part_start = boundary + 1
    return buffers.used[0]

unsafe fn css_find_delimiter(p: ptr<char>, at: ptr<i64>, end: i64, delimiter: char, alternate: char) -> i64:
    return css_scan_delimiter(p, at, end, delimiter, alternate, false)

unsafe fn css_scan_delimiter(p: ptr<char>, at: ptr<i64>, end: i64, delimiter: char, alternate: char, strict: bool) -> i64:
    let quote: char = '\0'
    let closes: [128]char
    let depth: i64 = 0
    while at[0] < end:
        let c: char = p[at[0]]
        if c == '\\':
            at[0] = min(end, at[0] + 2)
            continue
        if quote != '\0':
            if c == quote: quote = '\0'
        else:
            if c == '\'' or c == '"': quote = c
            else:
                if c == '/' and at[0] + 1 < end and p[at[0] + 1] == '*':
                    let comment: i64 = css_skip_comment(p, at, end)
                    if comment < 0: return -22
                    continue
                if depth == 0 and (c == delimiter or c == alternate): return at[0]
                if c == '(' or c == '[' or c == '{':
                    if depth == 128: return -22
                    closes[depth] = ')'
                    if c == '[': closes[depth] = ']'
                    elif c == '{': closes[depth] = '}'
                    depth += 1
                elif depth > 0 and c == closes[depth - 1]:
                    depth -= 1
                elif strict and (c == ')' or c == ']' or c == '}'): return -22
        at[0] += 1
    if quote != '\0' or depth != 0: return -22
    return end

unsafe fn css_property_equal(source: string, declaration: ptr<CssDeclaration>, property: string) -> bool:
    let p: ptr<char> = source as ptr<char>
    let q: ptr<char> = property as ptr<char>
    let n: i64 = __volt_strlen(property)
    if declaration.property_length != n: return false
    let i: i64 = 0
    while i < n:
        let a: i64 = p[declaration.property_start + i] as i64
        let b: i64 = q[i] as i64
        if a >= 65 and a <= 90: a += 32
        if b >= 65 and b <= 90: b += 32
        if a != b: return false
        i += 1
    return true

unsafe fn css_read_declaration(p: ptr<char>, position: ptr<i64>, end: i64, out: ptr<CssDeclaration>) -> i64:
    let start: i64 = position[0]
    let stop: i64 = css_find_delimiter(p, position, end, ';', '}')
    if stop < 0: return stop
    if stop < end and p[stop] == ';': position[0] += 1
    let at: i64 = start
    let colon: i64 = css_find_delimiter(p, &at, stop, ':', '{')
    if colon < 0 or colon >= stop or p[colon] != ':': return 1
    let property_end: i64 = css_value_end(p, start, colon)
    let value_start: i64 = css_trivia(p, colon + 1, stop)
    if value_start < 0: return 1
    let raw_value_end: i64 = css_value_end(p, value_start, stop)
    let value_end: i64 = css_important_start(p, value_start, raw_value_end)
    if property_end <= start: return 1
    if value_end <= value_start and (property_end - start < 3 or p[start] != '-' or p[start + 1] != '-'): return 1
    out[0] = CssDeclaration(0, start, property_end - start, value_start, value_end - value_start, value_end != raw_value_end)
    return 0

unsafe fn css_value_equal(source: string, declaration: ptr<CssDeclaration>, value: string) -> bool:
    return css_range_equal(source, declaration.value_start, declaration.value_length, value)

unsafe fn css_hex_digit(c: char) -> i64:
    let n: i64 = c as i64
    if n >= 48 and n <= 57: return n - 48
    if n >= 65 and n <= 70: return n - 55
    if n >= 97 and n <= 102: return n - 87
    return -1

unsafe fn css_color_value(source: string, declaration: ptr<CssDeclaration>) -> i64:
    if css_value_equal(source, declaration, "black"): return 0
    if css_value_equal(source, declaration, "white"): return 16777215
    if css_value_equal(source, declaration, "red"): return 16711680
    if css_value_equal(source, declaration, "green"): return 32768
    if css_value_equal(source, declaration, "blue"): return 255
    let p: ptr<char> = source as ptr<char>
    let start: i64 = declaration.value_start
    let length: i64 = declaration.value_length
    if length != 4 and length != 7: return -1
    if p[start] != '#': return -1
    let result: i64 = 0
    let i: i64 = 1
    while i < length:
        let high: i64 = css_hex_digit(p[start + i])
        if high < 0: return -1
        let component: i64 = high
        if length == 4:
            component = high * 17
        else:
            i += 1
            let low: i64 = css_hex_digit(p[start + i])
            if low < 0: return -1
            component = high * 16 + low
        result = result * 256 + component
        i += 1
    return result

unsafe fn css_margin_value(source: string, declaration: ptr<CssDeclaration>, out: ptr<i64>) -> bool:
    let p: ptr<char> = source as ptr<char>
    let start: i64 = declaration.value_start
    let length: i64 = declaration.value_length
    if length < 3 or p[start + length - 2] != 'p' or p[start + length - 1] != 'x': return false
    let end: i64 = start + length - 2
    let at: i64 = start
    let negative: bool = false
    if at < end and p[at] == '-':
        negative = true
        at += 1
    if at == end: return false
    let value: i64 = 0
    while at < end:
        let digit: i64 = p[at] as i64 - 48
        if digit < 0 or digit > 9: return false
        if value > 214748364: return false
        value = value * 10 + digit
        if value > 2147483647: return false
        at += 1
    if negative: out[0] = 0 - value
    else: out[0] = value
    return true

unsafe fn css_range_equal(source: string, start: i64, length: i64, value: string) -> bool:
    let p: ptr<char> = source as ptr<char>
    let q: ptr<char> = value as ptr<char>
    let n: i64 = __volt_strlen(value)
    if length != n: return false
    let i: i64 = 0
    while i < n:
        let a: i64 = p[start + i] as i64
        let b: i64 = q[i] as i64
        if a >= 65 and a <= 90: a += 32
        if b >= 65 and b <= 90: b += 32
        if a != b: return false
        i += 1
    return true

struct CssUnitRatio:
    numerator: i64
    denominator: i64

unsafe fn css_absolute_unit(source: string, start: i64, length: i64) -> CssUnitRatio:
    if css_range_equal(source, start, length, "px"): return CssUnitRatio(1, 1)
    if css_range_equal(source, start, length, "in"): return CssUnitRatio(96, 1)
    if css_range_equal(source, start, length, "cm"): return CssUnitRatio(4800, 127)
    if css_range_equal(source, start, length, "mm"): return CssUnitRatio(480, 127)
    if css_range_equal(source, start, length, "q"): return CssUnitRatio(120, 127)
    if css_range_equal(source, start, length, "pt"): return CssUnitRatio(4, 3)
    if css_range_equal(source, start, length, "pc"): return CssUnitRatio(16, 1)
    return CssUnitRatio(0, 1)

unsafe fn css_html_tag_equal(css_source: string, css_start: i64, css_length: i64, html_source: string, node: ptr<HtmlNode>) -> bool:
    if node.name_length != css_length: return false
    return css_bytes_equal((css_source as ptr<char>) + css_start, html_node_name(html_source, node), css_length, not node.xml)

unsafe fn css_same_element_type(source: string, a: ptr<HtmlNode>, b: ptr<HtmlNode>) -> bool:
    if a.name_length != b.name_length or a.namespace_length != b.namespace_length: return false
    if (a.foreign and not b.foreign) or (b.foreign and not a.foreign): return false
    let prefix: i64 = a.namespace_length
    let left: ptr<char> = html_node_name(source, a) - prefix
    let right: ptr<char> = html_node_name(source, b) - prefix
    return css_bytes_equal(left, right, prefix + a.name_length, not a.xml)

unsafe fn css_find_html_attribute(html_source: string, node: ptr<HtmlNode>, attributes: ptr<HtmlAttribute>, name: string) -> i64:
    let i: i64 = 0
    while i < node.attribute_count:
        let index: i64 = node.attribute_start + i
        if html_attribute_name_equal(html_source, &attributes[index], name): return index
        i += 1
    return -1

unsafe fn css_class_token(html_source: string, attribute: ptr<HtmlAttribute>, css_source: string, token_start: i64, token_length: i64) -> bool:
    let p: ptr<char> = html_source as ptr<char>
    let q: ptr<char> = css_source as ptr<char>
    let value_end: i64 = attribute.value_start + attribute.value_length
    let at: i64 = attribute.value_start
    while at < value_end:
        while at < value_end and html_space(p[at]): at += 1
        let word_start: i64 = at
        while at < value_end and not html_space(p[at]): at += 1
        if at - word_start == token_length:
            let i: i64 = 0
            let same: bool = true
            while i < token_length:
                if p[word_start + i] != q[token_start + i]: same = false
                i += 1
            if same: return true
    return false

fn css_ident_byte(c: char) -> bool:
    return (c >= 'a' and c <= 'z') or (c >= 'A' and c <= 'Z') or (c >= '0' and c <= '9') or c == '_' or c == '-' or c as i64 >= 128

unsafe fn css_ident_start(p: ptr<char>, at: i64, end: i64) -> bool:
    if at >= end: return false
    if p[at] == '-': at += 1
    return at < end and css_ident_byte(p[at]) and (p[at] < '0' or p[at] > '9')

fn css_combinator(c: char) -> bool:
    return c == '>' or c == '+' or c == '~'

unsafe fn css_compound_end(p: ptr<char>, at: i64, end: i64) -> i64:
    while at < end and not css_space(p[at]) and not css_combinator(p[at]):
        let comment: i64 = css_skip_comment(p, &at, end)
        if comment < 0: return -1
        if comment > 0: continue
        if p[at] == '[' or p[at] == '(':
            let close: char = ']'
            if p[at] == '(': close = ')'
            at += 1
            if css_find_delimiter(p, &at, end, close, close) < 0 or at == end: return -1
        at += 1
    return at

unsafe fn css_bytes_equal(a: ptr<char>, b: ptr<char>, length: i64, insensitive: bool) -> bool:
    let i: i64 = 0
    while i < length:
        let left: i64 = a[i] as i64
        let right: i64 = b[i] as i64
        if insensitive:
            if left >= 65 and left <= 90: left += 32
            if right >= 65 and right <= 90: right += 32
        if left != right: return false
        i += 1
    return true

unsafe fn css_attribute_value(text: ptr<char>, size: i64, value: ptr<char>, length: i64, op: char, insensitive: bool) -> bool:
    if op == '=': return size == length and css_bytes_equal(text, value, length, insensitive)
    if op == '|': return length <= size and (size == length or text[length] == '-') and css_bytes_equal(text, value, length, insensitive)
    if length == 0 or length > size: return false
    if op == '^': return css_bytes_equal(text, value, length, insensitive)
    if op == '$': return css_bytes_equal(text + size - length, value, length, insensitive)
    let start: i64 = 0
    if op == '*':
        # shortcut: bound substring selector work on large attribute values.
        if size > 4096 or length > 1024: return false
        while start <= size - length:
            if css_bytes_equal(text + start, value, length, insensitive): return true
            start += 1
    elif op == '~':
        while start < size:
            while start < size and html_space(text[start]): start += 1
            let stop: i64 = start
            while stop < size and not html_space(text[stop]): stop += 1
            if stop - start == length and css_bytes_equal(text + start, value, length, insensitive): return true
            start = stop
    return false

unsafe fn css_attribute_matches(source: string, start: i64, end: i64, html_source: string, node: ptr<HtmlNode>, attributes: ptr<HtmlAttribute>) -> bool:
    let p: ptr<char> = source as ptr<char>
    let name: i64 = css_trim_start(p, start, end)
    if not css_ident_start(p, name, end): return false
    let i: i64 = name
    while i < end and css_ident_byte(p[i]): i += 1
    let name_length: i64 = i - name
    if name_length == 0: return false
    let attr: ptr<HtmlAttribute> = 0 as ptr<HtmlAttribute>
    if node != (0 as ptr<HtmlNode>):
        let a: i64 = 0
        while a < node.attribute_count:
            let item: ptr<HtmlAttribute> = &attributes[node.attribute_start + a]
            if item.name_length == name_length and css_bytes_equal(p + name, (html_source as ptr<char>) + item.name_start, name_length, not item.decoded):
                attr = item
                break
            a += 1
        if attr == (0 as ptr<HtmlAttribute>): return false
    i = css_trim_start(p, i, end)
    if i == end: return true
    let op: char = p[i]
    if op != '=':
        if op != '^' and op != '$' and op != '*' and op != '~' and op != '|': return false
        i += 1
        if i == end or p[i] != '=': return false
    i = css_trim_start(p, i + 1, end)
    if i == end: return false
    let value: i64 = i
    let length: i64 = 0
    if p[i] == '"' or p[i] == '\'':
        let quote: char = p[i]
        i += 1
        value = i
        while i < end and p[i] != quote:
            if p[i] == '\\': return false
            i += 1
        if i == end: return false
        length = i - value
        i += 1
    else:
        if not css_ident_start(p, i, end): return false
        while i < end and css_ident_byte(p[i]): i += 1
        length = i - value
        if length == 0: return false
    let suffix: i64 = i
    i = css_trim_start(p, i, end)
    let insensitive: bool = false
    if i < end:
        if i == suffix: return false
        insensitive = p[i] == 'i' or p[i] == 'I'
        if not insensitive and p[i] != 's' and p[i] != 'S': return false
        if css_trim_start(p, i + 1, end) != end: return false
    if node == (0 as ptr<HtmlNode>): return true
    let text: ptr<char> = (html_source as ptr<char>) + attr.value_start
    if attr.decoded: return css_attribute_value(text, attr.value_length, p + value, length, op, insensitive)
    i = 0
    while i < attr.value_length and text[i] != '&': i += 1
    if i == attr.value_length: return css_attribute_value(text, attr.value_length, p + value, length, op, insensitive)
    if attr.value_length > 4096: return false
    let decoded: [4097]char
    let decoded_length: i64 = html_decode_range(text, attr.value_length, 0, attr.value_length, &decoded[0], 4097)
    if decoded_length < 0: return false
    return css_attribute_value(&decoded[0], decoded_length, p + value, length, op, insensitive)

unsafe fn css_nth_number(p: ptr<char>, at: ptr<i64>, end: i64) -> i64:
    let value: i64 = 0
    let first: i64 = at[0]
    while at[0] < end and p[at[0]] >= '0' and p[at[0]] <= '9':
        value = value * 10 + p[at[0]] as i64 - 48
        if value > 1000000: return -1
        at[0] += 1
    if at[0] == first: return -1
    return value

unsafe fn css_nth_matches(p: ptr<char>, start: i64, end: i64, ordinal: i64) -> bool:
    let i: i64 = css_trivia(p, start, end)
    if i < 0: return false
    end = css_value_end(p, i, end)
    if css_range_equal(p as string, i, end - i, "odd"): return ordinal == 0 or ordinal % 2 == 1
    if css_range_equal(p as string, i, end - i, "even"): return ordinal == 0 or ordinal % 2 == 0
    if i == end: return false
    let sign: i64 = 1
    if p[i] == '-' or p[i] == '+':
        if p[i] == '-': sign = -1
        i += 1
    let first: i64 = i
    let number: i64 = css_nth_number(p, &i, end)
    if number < 0 and i != first: return false
    if i == end: return number >= 0 and (ordinal == 0 or ordinal == number * sign)
    if p[i] != 'n' and p[i] != 'N': return false
    let step: i64 = max(1, number) * sign
    if number == 0: step = 0
    i = css_trivia(p, i + 1, end)
    if i < 0: return false
    let base: i64 = 0
    if i < end:
        if p[i] != '+' and p[i] != '-': return false
        sign = 1
        if p[i] == '-': sign = -1
        i = css_trivia(p, i + 1, end)
        if i < 0: return false
        let offset: i64 = css_nth_number(p, &i, end)
        if offset < 0 or i != end: return false
        base = offset * sign
    if ordinal == 0: return true
    if step == 0: return ordinal == base
    let delta: i64 = ordinal - base
    return delta % step == 0 and delta / step >= 0

# Find a separate `of` token, including forms such as `2 of.foo` and `2 of/**/.foo`.
unsafe fn css_nth_of(p: ptr<char>, start: i64, end: i64) -> i64:
    while start < end:
        let next: i64 = css_trivia(p, start, end)
        if next < 0: return end
        if next > start and next + 2 <= end and css_range_equal(p as string, next, 2, "of"):
            if next + 2 == end or not css_ident_byte(p[next + 2]): return next
        start = next + 1
    return end

unsafe fn css_sibling_position(context: ptr<CssMatchContext>, node: ptr<HtmlNode>, reverse: bool, typed: bool, limit: i64) -> i64:
    if context.sibling_order != (0 as ptr<CssSiblingOrder>):
        if typed:
            let index: i64 = ((node as i64) - (context.nodes as i64)) / sizeof(HtmlNode)
            if index < 0 or index >= context.node_count: return -1
            if reverse: return context.sibling_order[index].type_reverse
            return context.sibling_order[index].type_index
        let before: i64 = 0
        if node.previous_element >= context.node_count: return -1
        if node.previous_element >= 0: before = context.sibling_order[node.previous_element].index
        if not reverse: return before + 1
        if node.parent < 0 or node.parent >= context.node_count: return -1
        let last: i64 = context.nodes[node.parent].last_child
        if last < 0 or last >= context.node_count: return -1
        if context.nodes[last].kind != HTML_ELEMENT: last = context.nodes[last].previous_element
        if last < 0 or last >= context.node_count: return -1
        return context.sibling_order[last].index - before
    let neighbor: i64 = node.previous_element
    if reverse: neighbor = node.next_sibling
    let position: i64 = 1
    # shortcut: callers without a position index only scan a bounded sibling range.
    for visit in 0..8192:
        if neighbor < 0: return position
        if neighbor >= context.node_count: return -1
        let sibling: ptr<HtmlNode> = &context.nodes[neighbor]
        if sibling.kind == HTML_ELEMENT and (not typed or css_same_element_type(context.html_source, node, sibling)):
            position += 1
            if position == limit: return position
        if reverse: neighbor = sibling.next_sibling
        else: neighbor = sibling.previous_element
    return -1

unsafe fn css_logic_kind(source: string, start: i64, length: i64) -> i64:
    if css_range_equal(source, start, length, "is"): return 1
    if css_range_equal(source, start, length, "where"): return 2
    if css_range_equal(source, start, length, "not"): return 3
    if css_range_equal(source, start, length, "has"): return 4
    return 0

const CSS_LOGIC_NTH_FILTER: i64 = 5

unsafe fn css_relative_match(context: ptr<CssMatchContext>, anchor: i64, parts: ptr<CssSelectorPart>, part: i64, count: i64, depth: i64, strict: bool, work: ptr<i64>) -> bool:
    let nodes: ptr<HtmlNode> = context.nodes
    let relation: char = parts[part].relation
    let candidate: i64 = nodes[anchor].first_child
    let limit: i64 = context.node_count
    if relation == '+' or relation == '~': candidate = nodes[anchor].next_sibling
    if relation == ' ' and candidate > anchor:
        # The HTML tree stores each subtree as a contiguous preorder range.
        let ancestor: i64 = anchor
        while ancestor > 0:
            let next: i64 = nodes[ancestor].next_sibling
            if next > ancestor:
                limit = min(limit, next)
                break
            let parent: i64 = nodes[ancestor].parent
            if parent < 0 or parent >= ancestor: break
            ancestor = parent
    while candidate > anchor and candidate < limit:
        if work[0] <= 0:
            work[0] = -1
            return false
        if nodes[candidate].kind == HTML_ELEMENT:
            if css_selector_part_matches(context, &parts[part], candidate, depth, strict, true, work):
                if part + 1 == count or css_relative_match(context, candidate, parts, part + 1, count, depth, strict, work): return true
            if relation == '+': return false
        else: work[0] -= 1
        if relation == ' ': candidate += 1
        else:
            let next: i64 = nodes[candidate].next_sibling
            if next <= candidate: break
            candidate = next
    return false

unsafe fn css_has_matches(p: ptr<char>, start: i64, end: i64, node: ptr<HtmlNode>, context: ptr<CssMatchContext>, depth: i64, strict: bool, work: ptr<i64>) -> bool:
    let parts: [32]CssSelectorPart
    let ends: [32]i64
    let first: i64 = start
    let arms: i64 = 0
    for arm in 0..32:
        let stop: i64 = start
        if css_find_delimiter(p, &stop, end, ',', ',') < 0: return false
        let count: i64 = css_read_parts(p, start, stop, &parts[0], true)
        if not css_validate_compounds(p, &parts[0], count, depth + 1, strict, true, work): return false
        ends[arm] = stop
        arms += 1
        if stop == end: break
        start = stop + 1
    if ends[arms - 1] != end: return false
    if node == (0 as ptr<HtmlNode>): return true
    let anchor: i64 = ((node as i64) - (context.nodes as i64)) / sizeof(HtmlNode)
    if anchor < 0 or anchor >= context.node_count: return false
    let limited: bool = false
    start = first
    for arm in 0..arms:
        let count: i64 = css_read_parts(p, start, ends[arm], &parts[0], true)
        # A large unsuccessful scan cannot consume the work reserved for other arms.
        let allowance: i64 = work[0] / (arms - arm)
        let remaining: i64 = allowance
        let matched: bool = css_relative_match(context, anchor, &parts[0], 0, count, depth + 1, strict, &remaining)
        work[0] -= allowance - max(0, remaining)
        if matched: return true
        if remaining < 0: limited = true
        start = ends[arm] + 1
    if limited: work[0] = -1  # An incomplete search must not become true inside :not().
    return false

unsafe fn css_logic_matches(source: string, start: i64, end: i64, kind: i64, node: ptr<HtmlNode>, context: ptr<CssMatchContext>, depth: i64, strict: bool, inside_has: bool, work: ptr<i64>) -> bool:
    if depth >= 8 or end - start > 2048: return false
    let p: ptr<char> = source as ptr<char>
    if kind == 4:
        if inside_has: return false
        return css_has_matches(p, start, end, node, context, depth, strict, work)
    let valid: i64 = 0
    for arm in 0..32:
        let stop: i64 = start
        if css_find_delimiter(p, &stop, end, ',', ',') < 0: return false
        let first: i64 = css_trivia(p, start, stop)
        if first < 0: return false
        let last: i64 = css_value_end(p, first, stop)
        let supported: bool = first < last
        if supported and (strict or kind == 3 or node == (0 as ptr<HtmlNode>)):
            supported = css_validate_parts(p, first, last, depth + 1, strict, inside_has, false, work)
            if work[0] < 0: return false
        if supported:
            valid += 1
            if node != (0 as ptr<HtmlNode>):
                let matched: bool = false
                if css_compound_end(p, first, last) == last:
                    matched = css_match_compound_depth(source, first, last - first, context.html_source, node, context.attributes, context, depth + 1, strict, inside_has, work)
                else:
                    let index: i64 = ((node as i64) - (context.nodes as i64)) / sizeof(HtmlNode)
                    matched = css_match_tree_parts(context, first, last, index, depth + 1, strict, inside_has, work)
                if work[0] < 0: return false
                if matched: return kind != 3
        elif strict or kind >= 3: return false
        if stop == end:
            if kind == 3: return valid > 0
            # An empty forgiving list is valid, but never matches an element.
            return node == (0 as ptr<HtmlNode>) and (valid > 0 or not strict)
        start = stop + 1
    return false

unsafe fn css_nth_filtered(p: ptr<char>, start: i64, filter: i64, end: i64, node: ptr<HtmlNode>, context: ptr<CssMatchContext>, reverse: bool, depth: i64, strict: bool, inside_has: bool, work: ptr<i64>) -> bool:
    if not css_nth_matches(p, start, filter, 0): return false
    let list: i64 = filter + 2
    let source: string = p as string
    if not css_logic_matches(source, list, end, CSS_LOGIC_NTH_FILTER, 0 as ptr<HtmlNode>, context, depth, strict, inside_has, work): return false
    if node == (0 as ptr<HtmlNode>): return true
    let simple: i64 = css_trivia(p, list, end)
    if simple >= 0 and simple < end and p[simple] == '*' and css_trivia(p, simple + 1, end) == end:
        let ordinal: i64 = css_sibling_position(context, node, reverse, false, 0)
        return ordinal > 0 and css_nth_matches(p, start, filter, ordinal)
    if not css_logic_matches(source, list, end, 1, node, context, depth, false, inside_has, work): return false
    let ordinal: i64 = 1
    let neighbor: i64 = node.previous_element
    if reverse: neighbor = node.next_sibling
    while neighbor >= 0:
        if work[0] <= 0:
            work[0] = -1
            return false
        if neighbor >= context.node_count: return false
        let sibling: ptr<HtmlNode> = &context.nodes[neighbor]
        if sibling.kind == HTML_ELEMENT:
            if css_logic_matches(source, list, end, 1, sibling, context, depth, false, inside_has, work): ordinal += 1
            if work[0] < 0: return false
        else: work[0] -= 1
        let next: i64 = sibling.previous_element
        if reverse: next = sibling.next_sibling
        if next >= 0 and ((reverse and next <= neighbor) or (not reverse and next >= neighbor)): return false
        neighbor = next
    return css_nth_matches(p, start, filter, ordinal)

unsafe fn css_lang_read_range(p: ptr<char>, start: i64, end: i64, out: ptr<char>) -> i64:
    let at: i64 = css_trivia(p, start, end)
    if at < 0 or at == end: return -1
    let quote: char = p[at]
    let quoted: bool = quote == '\'' or quote == '"'
    if quoted: at += 1
    elif not css_ident_start(p, at, end) and p[at] != '\\' and not (p[at] == '-' and at + 1 < end and p[at + 1] == '\\'): return -1
    let used: i64 = 0
    let closed: bool = not quoted
    while at < end:
        let c: char = p[at]
        if quoted and c == quote:
            at += 1
            closed = true
            break
        if c == '\\':
            at += 1
            if at == end: return -1
            c = p[at]
            if c == '\r' or c == '\n' or c == 12 as char:
                if not quoted: return -1
                at += 1
                if c == '\r' and at < end and p[at] == '\n': at += 1
                continue
            let digit: i64 = css_hex_digit(c)
            if digit >= 0:
                let value: i64 = 0
                for i in 0..6:
                    value = value * 16 + digit
                    at += 1
                    if at == end: break
                    digit = css_hex_digit(p[at])
                    if digit < 0: break
                if at < end and (css_space(p[at]) or p[at] == 12 as char):
                    if p[at] == '\r' and at + 1 < end and p[at + 1] == '\n': at += 1
                    at += 1
                c = '?'
                if value > 0 and value < 128: c = value as char
            else: at += 1
        else:
            if quoted:
                if c == '\r' or c == '\n' or c == 12 as char: return -1
            elif not css_ident_byte(c): break
            at += 1
        if used < CSS_LANG_LIMIT: out[used] = c
        used += 1
    if not closed or css_trivia(p, at, end) != end: return -1
    return used

unsafe fn css_lang_element(node: ptr<HtmlNode>, context: ptr<CssMatchContext>, out: ptr<char>, work: ptr<i64>) -> i64:
    let current: ptr<HtmlNode> = node
    let index: i64 = ((node as i64) - (context.nodes as i64)) / sizeof(HtmlNode)
    if index < 1 or index >= context.node_count: return -1
    while index > 0:
        if work[0] <= 0:
            work[0] = -1
            return -1
        work[0] -= 1
        let attr: i64 = -1
        if current.xml: attr = css_find_html_attribute(context.html_source, current, context.attributes, "xml:lang")
        if attr < 0 and not current.foreign: attr = css_find_html_attribute(context.html_source, current, context.attributes, "lang")
        if attr >= 0:
            let language: ptr<HtmlAttribute> = &context.attributes[attr]
            if not language.has_value or language.value_length == 0: return 0
            let text: [256]char
            let length: i64 = language.value_length
            let source: ptr<char> = (context.html_source as ptr<char>) + language.value_start
            if language.decoded: return css_lang_normalize(source, length, false, out)
            let size: i64 = html_decode_range(source, length, 0, length, &text[0], 256)
            return css_lang_normalize(&text[0], size, false, out)
        if current.parent < 0 or current.parent >= index: return -1
        index = current.parent
        current = &context.nodes[index]
    return 0

unsafe fn css_lang_select(p: ptr<char>, start: i64, end: i64, node: ptr<HtmlNode>, context: ptr<CssMatchContext>, work: ptr<i64>) -> bool:
    let tag: [255]char
    let tag_size: i64 = -1
    if node != (0 as ptr<HtmlNode>): tag_size = css_lang_element(node, context, &tag[0], work)
    let matches: bool = node == (0 as ptr<HtmlNode>)
    let text: [255]char
    let range: [255]char
    for arm in 0..32:
        let stop: i64 = start
        if css_find_delimiter(p, &stop, end, ',', ',') < 0: return false
        let length: i64 = css_lang_read_range(p, start, stop, &text[0])
        if length < 0: return false
        if not matches:
            let size: i64 = css_lang_normalize(&text[0], length, true, &range[0])
            matches = css_lang_match(&tag[0], tag_size, &range[0], size)
        if stop == end: return matches
        start = stop + 1
    return false

unsafe fn css_pseudo_matches(p: ptr<char>, at: ptr<i64>, end: i64, node: ptr<HtmlNode>, context: ptr<CssMatchContext>, depth: i64, strict: bool, inside_has: bool, work: ptr<i64>) -> bool:
    let start: i64 = at[0]
    while at[0] < end and css_ident_byte(p[at[0]]): at[0] += 1
    let name: i64 = at[0] - start
    if name == 0 or (node != (0 as ptr<HtmlNode>) and context == (0 as ptr<CssMatchContext>)): return false
    let source: string = p as string
    if at[0] < end and p[at[0]] == '(':
        let logic: i64 = css_logic_kind(source, start, name)
        let first: i64 = at[0] + 1
        at[0] = first
        let close: i64 = css_find_delimiter(p, at, end, ')', ')')
        if close < 0 or close == end: return false
        at[0] += 1
        if logic > 0: return css_logic_matches(source, first, close, logic, node, context, depth, strict, inside_has, work)
        if css_range_equal(source, start, name, "lang"): return css_lang_select(p, first, close, node, context, work)
        let reverse: bool = css_range_equal(source, start, name, "nth-last-child") or css_range_equal(source, start, name, "nth-last-of-type")
        let typed: bool = css_range_equal(source, start, name, "nth-of-type") or css_range_equal(source, start, name, "nth-last-of-type")
        if not reverse and not typed and not css_range_equal(source, start, name, "nth-child"): return false
        if not typed:
            let filter: i64 = css_nth_of(p, first, close)
            if filter < close: return css_nth_filtered(p, first, filter, close, node, context, reverse, depth, strict, inside_has, work)
        if node == (0 as ptr<HtmlNode>): return css_nth_matches(p, first, close, 0)
        let ordinal: i64 = css_sibling_position(context, node, reverse, typed, 0)
        return ordinal > 0 and css_nth_matches(p, first, close, ordinal)
    if css_range_equal(source, start, name, "root"):
        return node == (0 as ptr<HtmlNode>) or (node.parent == 0 and context.nodes[0].kind == HTML_DOCUMENT)
    if css_range_equal(source, start, name, "empty"): return node == (0 as ptr<HtmlNode>) or node.first_child < 0
    if css_range_equal(source, start, name, "link") or css_range_equal(source, start, name, "any-link"):
        return node == (0 as ptr<HtmlNode>) or ((html_name_equal(context.html_source, node, "a") or html_name_equal(context.html_source, node, "area")) and css_find_html_attribute(context.html_source, node, context.attributes, "href") >= 0)
    let typed: bool = css_range_equal(source, start, name, "first-of-type") or css_range_equal(source, start, name, "last-of-type") or css_range_equal(source, start, name, "only-of-type")
    let first: bool = css_range_equal(source, start, name, "first-child") or css_range_equal(source, start, name, "first-of-type")
    let last: bool = css_range_equal(source, start, name, "last-child") or css_range_equal(source, start, name, "last-of-type")
    let only: bool = css_range_equal(source, start, name, "only-child") or css_range_equal(source, start, name, "only-of-type")
    if not first and not last and not only: return false
    if node == (0 as ptr<HtmlNode>): return true
    if (first or only) and css_sibling_position(context, node, false, typed, 2) != 1: return false
    if (last or only) and css_sibling_position(context, node, true, typed, 2) != 1: return false
    return true

# Matches compounds composed of a tag, classes, IDs and simple attribute selectors.
unsafe fn css_selector_matches(source: string, selector: ptr<CssSelector>, html_source: string, node: ptr<HtmlNode>, attributes: ptr<HtmlAttribute>) -> bool:
    let source_length: i64 = __volt_strlen(source)
    if selector.start < 0 or selector.length < 0 or selector.start > source_length or selector.length > source_length - selector.start: return false
    return css_match_compound(source, selector.start, selector.length, html_source, node, attributes, 0 as ptr<CssMatchContext>)

unsafe fn css_match_compound(source: string, start: i64, length: i64, html_source: string, node: ptr<HtmlNode>, attributes: ptr<HtmlAttribute>, context: ptr<CssMatchContext>) -> bool:
    let work: i64 = 4096
    return css_match_compound_depth(source, start, length, html_source, node, attributes, context, 0, false, false, &work)

unsafe fn css_match_compound_depth(source: string, start: i64, length: i64, html_source: string, node: ptr<HtmlNode>, attributes: ptr<HtmlAttribute>, context: ptr<CssMatchContext>, depth: i64, strict: bool, inside_has: bool, work: ptr<i64>) -> bool:
    # Nested selector lists share the outer match's budget, including backtracking.
    if work[0] <= 0:
        work[0] = -1
        return false
    work[0] -= 1
    if node != (0 as ptr<HtmlNode>) and node.kind != HTML_ELEMENT: return false
    let p: ptr<char> = source as ptr<char>
    let end: i64 = start + length
    let at: i64 = start
    if at < end and p[at] == '*':
        at += 1
    elif at < end and css_ident_byte(p[at]):
        if not css_ident_start(p, at, end): return false
        let tag_start: i64 = at
        while at < end and css_ident_byte(p[at]): at += 1
        if node != (0 as ptr<HtmlNode>) and not css_html_tag_equal(source, tag_start, at - tag_start, html_source, node): return false
    while at < end:
        let comment: i64 = css_skip_comment(p, &at, end)
        if comment < 0: return false
        if comment > 0: continue
        let marker: char = p[at]
        at += 1
        if marker == '[':
            let attribute: i64 = at
            if css_find_delimiter(p, &at, end, ']', ']') < 0 or at == end: return false
            if not css_attribute_matches(source, attribute, at, html_source, node, attributes): return false
            at += 1
            continue
        if marker == ':':
            if not css_pseudo_matches(p, &at, end, node, context, depth, strict, inside_has, work): return false
            continue
        if marker != '.' and marker != '#': return false
        let name_start: i64 = at
        if not css_ident_start(p, at, end): return false
        while at < end and css_ident_byte(p[at]): at += 1
        if at == name_start: return false
        if node == (0 as ptr<HtmlNode>): continue
        let name_length: i64 = at - name_start
        if marker == '.':
            let class_index: i64 = css_find_html_attribute(html_source, node, attributes, "class")
            if class_index < 0 or not css_class_token(html_source, &attributes[class_index], source, name_start, name_length): return false
        else:
            let id_index: i64 = css_find_html_attribute(html_source, node, attributes, "id")
            if id_index < 0 or not attributes[id_index].has_value: return false
            let attr: ptr<HtmlAttribute> = &attributes[id_index]
            if attr.value_length != name_length or not css_bytes_equal(p + name_start, (html_source as ptr<char>) + attr.value_start, name_length, false): return false
    return length > 0

unsafe fn css_selector_part_matches(context: ptr<CssMatchContext>, part: ptr<CssSelectorPart>, node_index: i64, depth: i64, strict: bool, inside_has: bool, work: ptr<i64>) -> bool:
    if node_index < 0 or node_index >= context.node_count: return false
    return css_match_compound_depth(context.css_source, part.start, part.length, context.html_source, &context.nodes[node_index], context.attributes, context, depth, strict, inside_has, work)

# Supports descendants, direct children and previous element siblings.
unsafe fn css_selector_matches_tree(context: ptr<CssMatchContext>) -> bool:
    return css_selector_matches_tree_range(context, __volt_strlen(context.css_source))

unsafe fn css_selector_step(context: ptr<CssMatchContext>, node: i64, relation: char) -> i64:
    let previous: i64 = context.nodes[node].parent
    if relation == '+' or relation == '~': previous = context.nodes[node].previous_element
    if previous < 0 or previous >= node: return -1
    return previous

unsafe fn css_selector_matches_tree_range(context: ptr<CssMatchContext>, source_length: i64) -> bool:
    if context.node_count < 1 or context.node_index < 0 or context.node_index >= context.node_count: return false
    if context.selector.start < 0 or context.selector.length < 1 or context.selector.start > source_length or context.selector.length > source_length - context.selector.start: return false
    let work: i64 = 4096
    return css_match_tree_parts(context, context.selector.start, context.selector.start + context.selector.length, context.node_index, 0, false, false, &work)

unsafe fn css_match_tree_parts(context: ptr<CssMatchContext>, start: i64, end: i64, index: i64, depth: i64, strict: bool, inside_has: bool, work: ptr<i64>) -> bool:
    let parts: [32]CssSelectorPart
    let count: i64 = css_read_parts(context.css_source as ptr<char>, start, end, &parts[0], false)
    if count < 1: return false
    let part: i64 = count - 1
    if not css_selector_part_matches(context, &parts[part], index, depth, strict, inside_has, work): return false
    if part == 0: return true
    let choices: [32]i64
    part -= 1
    choices[part] = css_selector_step(context, index, parts[part + 1].relation)
    while part < count - 1 and work[0] >= 0:
        let candidate: i64 = choices[part]
        if candidate < 0:
            part += 1
            continue
        let relation: char = parts[part + 1].relation
        choices[part] = -1
        if relation == ' ' or relation == '~': choices[part] = css_selector_step(context, candidate, relation)
        if not css_selector_part_matches(context, &parts[part], candidate, depth, strict, inside_has, work): continue
        if part == 0: return true
        part -= 1
        choices[part] = css_selector_step(context, candidate, parts[part + 1].relation)
    return false

unsafe fn css_read_parts(p: ptr<char>, position: i64, end: i64, parts: ptr<CssSelectorPart>, relative: bool) -> i64:
    let count: i64 = 0
    let relation: char = ' '
    while position < end:
        position = css_trivia(p, position, end)
        if position < 0: return -1
        if position >= end: break
        if css_combinator(p[position]):
            if count == 0 and not relative: return -1
            relation = p[position]
            position += 1
            position = css_trivia(p, position, end)
            if position < 0 or position >= end: return -1
        if count >= 32: return -1
        let start: i64 = position
        position = css_compound_end(p, position, end)
        if position <= start: return -1
        parts[count] = CssSelectorPart(start, position - start, relation)
        count += 1
        relation = ' '
    return count

unsafe fn css_validate_compounds(p: ptr<char>, parts: ptr<CssSelectorPart>, count: i64, depth: i64, strict: bool, inside_has: bool, work: ptr<i64>) -> bool:
    if count < 1: return false
    for i in 0..count:
        if not css_match_compound_depth(p as string, parts[i].start, parts[i].length, "", 0 as ptr<HtmlNode>, 0 as ptr<HtmlAttribute>, 0 as ptr<CssMatchContext>, depth, strict, inside_has, work): return false
    return true

unsafe fn css_validate_parts(p: ptr<char>, start: i64, end: i64, depth: i64, strict: bool, inside_has: bool, relative: bool, work: ptr<i64>) -> bool:
    let parts: [32]CssSelectorPart
    return css_validate_compounds(p, &parts[0], css_read_parts(p, start, end, &parts[0], relative), depth, strict, inside_has, work)

unsafe fn css_selector_supported(p: ptr<char>, start: i64, end: i64) -> bool:
    let work: i64 = 1024
    return css_validate_parts(p, start, end, 0, true, false, false, &work) and css_specificity_range(p, start, end) >= 0

unsafe fn css_selector_valid(p: ptr<char>, start: i64, end: i64) -> bool:
    let work: i64 = 1024
    return css_validate_parts(p, start, end, 0, false, false, false, &work)

unsafe fn css_selector_specificity(source: string, selector: ptr<CssSelector>) -> i64:
    let length: i64 = __volt_strlen(source)
    if selector.start < 0 or selector.length < 1 or selector.start > length or selector.length > length - selector.start: return -1
    return css_specificity_range(source as ptr<char>, selector.start, selector.start + selector.length)

unsafe fn css_specificity_range(p: ptr<char>, start: i64, end: i64) -> i64:
    return css_specificity_depth(p, start, end, 0, false)

unsafe fn css_logic_specificity(p: ptr<char>, start: i64, end: i64, kind: i64, depth: i64, inside_has: bool) -> i64:
    if depth >= 8 or end - start > 2048: return -1
    if kind == 4 and inside_has: return -1
    let relative: bool = kind == 4
    let best: i64 = 0
    let work: i64 = 1024
    for arm in 0..32:
        let stop: i64 = start
        if css_find_delimiter(p, &stop, end, ',', ',') < 0: return -1
        let first: i64 = css_trivia(p, start, stop)
        if first < 0: return -1
        let last: i64 = css_value_end(p, first, stop)
        let supported: bool = first < last and css_validate_parts(p, first, last, depth + 1, false, inside_has or relative, relative, &work)
        if work < 0: return -1
        if supported: best = max(best, css_specificity_depth(p, first, last, depth + 1, inside_has or relative))
        elif kind >= 3: return -1
        if stop == end:
            if kind == 2: return 0
            return best
        start = stop + 1
    return -1

unsafe fn css_specificity_depth(p: ptr<char>, start: i64, end: i64, depth: i64, inside_has: bool) -> i64:
    let at: i64 = start
    let ids: i64 = 0
    let classes: i64 = 0
    let tags: i64 = 0
    let compound_start: bool = true
    let type_seen: bool = false
    while at < end:
        let comment: i64 = css_skip_comment(p, &at, end)
        if comment < 0: return -1
        if comment > 0: continue
        if p[at] == '[':
            at += 1
            if css_find_delimiter(p, &at, end, ']', ']') < 0 or at == end: return -1
            classes += 1
            compound_start = false
        elif p[at] == ':':
            let name: i64 = at + 1
            at = name
            while at < end and css_ident_byte(p[at]): at += 1
            if at == name: return -1
            let kind: i64 = css_logic_kind(p as string, name, at - name)
            let score: i64 = 1000
            if at < end and p[at] == '(':
                let child_index: bool = css_range_equal(p as string, name, at - name, "nth-child") or css_range_equal(p as string, name, at - name, "nth-last-child")
                at += 1
                let first: i64 = at
                if css_find_delimiter(p, &at, end, ')', ')') < 0 or at == end: return -1
                if kind > 0: score = css_logic_specificity(p, first, at, kind, depth, inside_has)
                elif child_index:
                    let filter: i64 = css_nth_of(p, first, at)
                    if filter < at:
                        if not css_nth_matches(p, first, filter, 0): return -1
                        let extra: i64 = css_logic_specificity(p, filter + 2, at, CSS_LOGIC_NTH_FILTER, depth, inside_has)
                        if extra < 0: return -1
                        score += extra
                at += 1
            if score < 0: return -1
            ids += score / 1000000
            classes += (score / 1000) % 1000
            tags += score % 1000
            compound_start = false
            continue
        elif css_space(p[at]) or css_combinator(p[at]):
            compound_start = true
            type_seen = false
        else:
            if p[at] == '#': ids += 1
            if p[at] == '.': classes += 1
            if compound_start and p[at] != '#' and p[at] != '.' and p[at] != '*' and not type_seen:
                tags += 1
                type_seen = true
            compound_start = false
        at += 1
    if ids > 999 or classes > 999 or tags > 999: return -1
    return ids * 1000000 + classes * 1000 + tags

# Return the winning declaration index for one property, or -1 if unmatched.
unsafe fn css_cascade_property(context: ptr<CssCascadeContext>, property: string) -> Result<i64, i32>:
    return css_cascade_supported(context, property, false, __volt_strlen(context.css_source))

fn css_rule_priority(layer_order: i64, specificity: i64, important: bool) -> i64:
    let order: i64 = layer_order
    if order == 0: order = CSS_LAYER_LIMIT + 1
    if important: order = CSS_LAYER_LIMIT + 1 - order
    return order * CSS_SPECIFICITY_STRIDE + specificity

unsafe fn css_cascade_supported(context: ptr<CssCascadeContext>, property: string, skip_unsupported: bool, css_length: i64) -> Result<i64, i32>:
    if context.rule_count < 0 or context.rule_count > 1024 or context.selector_count < 0 or context.selector_count > 4096 or context.declaration_count < 0 or context.declaration_count > 8192: return Err(22 as i32)
    if context.node_count < 1 or context.node_index < 0 or context.node_index >= context.node_count: return Err(22 as i32)
    let winner: i64 = -1
    let winner_priority: i64 = -1
    let rule_index: i64 = 0
    while rule_index < context.rule_count:
        let rule: ptr<CssRule> = &context.rules[rule_index]
        if rule.layer_order < 0 or rule.layer_order > CSS_LAYER_LIMIT: return Err(22 as i32)
        if rule.selector_start < 0 or rule.selector_count < 0 or rule.selector_start > context.selector_count or rule.selector_count > context.selector_count - rule.selector_start: return Err(22 as i32)
        let matched_specificity: i64 = -1
        let selector_offset: i64 = 0
        while selector_offset < rule.selector_count:
            let selector_index: i64 = rule.selector_start + selector_offset
            let selector: ptr<CssSelector> = &context.selectors[selector_index]
            if selector.owner != rule_index: return Err(22 as i32)
            let match_context: CssMatchContext = CssMatchContext(context.css_source, selector, context.html_source, context.nodes, context.attributes, context.node_count, context.node_index, 0 as ptr<CssSiblingOrder>)
            if css_selector_matches_tree_range(&match_context, css_length):
                let specificity: i64 = css_specificity_range(context.css_source as ptr<char>, selector.start, selector.start + selector.length)
                if specificity < 0: return Err(22 as i32)
                if specificity > matched_specificity: matched_specificity = specificity
            selector_offset += 1
        if matched_specificity >= 0 and rule.selector_count > 1:
            for i in rule.selector_start..rule.selector_start + rule.selector_count:
                let selector: ptr<CssSelector> = &context.selectors[i]
                if selector.start < 0 or selector.length < 1 or selector.start > css_length or selector.length > css_length - selector.start or not css_selector_valid(context.css_source as ptr<char>, selector.start, selector.start + selector.length):
                    matched_specificity = -1
                    break
        if matched_specificity >= 0:
            if rule.declaration_start < 0 or rule.declaration_count < 0 or rule.declaration_start > context.declaration_count or rule.declaration_count > context.declaration_count - rule.declaration_start: return Err(22 as i32)
            let declaration_offset: i64 = 0
            while declaration_offset < rule.declaration_count:
                let declaration_index: i64 = rule.declaration_start + declaration_offset
                let declaration: ptr<CssDeclaration> = &context.declarations[declaration_index]
                if declaration.owner != rule_index: return Err(22 as i32)
                if declaration.property_start < 0 or declaration.property_length < 1 or declaration.value_start < 0 or declaration.value_length < 0 or declaration.property_start > css_length or declaration.property_length > css_length - declaration.property_start or declaration.value_start > css_length or declaration.value_length > css_length - declaration.value_start: return Err(22 as i32)
                if css_matches_property(context.css_source, declaration, property, skip_unsupported) and (not skip_unsupported or css_supported_value(context.css_source, declaration, property)):
                    let priority: i64 = css_rule_priority(rule.layer_order, matched_specificity, declaration.important)
                    if declaration.important: priority += CSS_CASCADE_TIER_STRIDE
                    if priority > winner_priority or (priority == winner_priority and declaration_index > winner):
                        winner = declaration_index
                        winner_priority = priority
                declaration_offset += 1
        rule_index += 1
    return Ok(winner)

unsafe fn css_matches_property(source: string, declaration: ptr<CssDeclaration>, property: string, browser: bool) -> bool:
    if css_property_equal(source, declaration, property): return true
    return browser and property == "background" and css_property_equal(source, declaration, "background-color")

unsafe fn css_supported_value(source: string, declaration: ptr<CssDeclaration>, property: string) -> bool:
    if property == "color": return css_color_value(source, declaration) >= 0
    if property == "background": return css_color_value(source, declaration) >= 0 or css_value_equal(source, declaration, "transparent")
    if property == "margin":
        let margin: i64 = 0
        return css_margin_value(source, declaration, &margin) and margin >= 0
    if property == "display":
        return css_value_equal(source, declaration, "none") or css_value_equal(source, declaration, "block") or css_value_equal(source, declaration, "inline")
    return true

unsafe fn css_collect_style_attribute(context: ptr<CssCascadeContext>, output: ptr<char>, names: ptr<string>, winners: ptr<CssDeclaration>, html_length: i64) -> bool:
    let node: ptr<HtmlNode> = &context.nodes[context.node_index]
    if node.kind != HTML_ELEMENT: return false
    let index: i64 = css_find_html_attribute(context.html_source, node, context.attributes, "style")
    if index < 0: return false
    let attr: ptr<HtmlAttribute> = &context.attributes[index]
    if not attr.has_value: return false
    # shortcut: ignore oversized style attributes until declaration parsing can read directly from the DOM range.
    let length: i64 = html_decode_attribute_range(context.html_source as ptr<char>, html_length, attr, output, 4097)
    if length <= 0: return false
    let source: string = output as string
    let position: i64 = 0
    while position < length:
        css_skip_space(output, &position, length)
        if position >= length: break
        let comment: i64 = css_skip_comment(output, &position, length)
        if comment < 0: return false
        if comment > 0: continue
        if output[position] == ';':
            position += 1
            continue
        let declaration: CssDeclaration
        if css_read_declaration(output, &position, length, &declaration) != 0: return false
        if position < length and output[position] == '}': return false
        let field: i64 = 0
        while field < 4:
            if css_matches_property(source, &declaration, names[field], true) and css_supported_value(source, &declaration, names[field]):
                if not winners[field].important or declaration.important: winners[field] = declaration
                break
            field += 1
    return true

unsafe fn css_compute_style(context: ptr<CssCascadeContext>, style: ptr<CssComputedStyle>) -> Result<i64, i32>:
    style.color = -1
    style.background = -1
    style.margin = -1
    style.display = -1
    let result: Result<i64, i32> = css_cascade_property(context, "color")
    match result:
        Ok(index): style.color = index
        Err(error): return Err(error)
    match css_cascade_property(context, "background"):
        Ok(index): style.background = index
        Err(error): return Err(error)
    match css_cascade_property(context, "margin"):
        Ok(index): style.margin = index
        Err(error): return Err(error)
    match css_cascade_property(context, "display"):
        Ok(index): style.display = index
        Err(error): return Err(error)
    let count: i64 = 0
    if style.color >= 0: count += 1
    if style.background >= 0: count += 1
    if style.margin >= 0: count += 1
    if style.display >= 0: count += 1
    return Ok(count)

unsafe fn css_resolve_style(context: ptr<CssCascadeContext>, style: ptr<CssResolvedStyle>) -> Result<i64, i32>:
    let lengths: CssSourceLengths = CssSourceLengths(__volt_strlen(context.css_source), 0)
    return css_resolve_supported(context, style, false, 0, &lengths)

struct CssSourceLengths:
    css: i64
    html: i64

unsafe fn css_resolve_supported(context: ptr<CssCascadeContext>, style: ptr<CssResolvedStyle>, skip_unsupported: bool, inherited_color: i64, lengths: ptr<CssSourceLengths>) -> Result<i64, i32>:
    style.color_rgb = inherited_color
    style.background_rgb = -1
    style.margin_px = 0
    style.display = 1
    let names: [4]string = ["color", "background", "margin", "display"]
    let inline_bytes: [4097]char
    let inline_winners: [4]CssDeclaration
    let has_inline: bool = skip_unsupported and css_collect_style_attribute(context, &inline_bytes[0], &names[0], &inline_winners[0], lengths.html)
    let field: i64 = 0
    while field < 4:
        let index: i64 = -1
        match css_cascade_supported(context, names[field], skip_unsupported, lengths.css):
            Ok(found): index = found
            Err(error): return Err(error)
        let declaration: ptr<CssDeclaration> = 0 as ptr<CssDeclaration>
        let source: string = context.css_source
        if index >= 0: declaration = &context.declarations[index]
        if has_inline and inline_winners[field].value_length > 0:
            if declaration == (0 as ptr<CssDeclaration>) or not declaration.important or inline_winners[field].important:
                declaration = &inline_winners[field]
                source = (&inline_bytes[0]) as string
        if declaration != (0 as ptr<CssDeclaration>):
            if field == 0:
                style.color_rgb = css_color_value(source, declaration)
                if style.color_rgb < 0: return Err(95 as i32)
            elif field == 1:
                style.background_rgb = css_color_value(source, declaration)
                if style.background_rgb < 0 and not (skip_unsupported and css_value_equal(source, declaration, "transparent")): return Err(95 as i32)
            elif field == 2:
                if not css_margin_value(source, declaration, &style.margin_px): return Err(95 as i32)
            else:
                if css_value_equal(source, declaration, "none"): style.display = 0
                elif css_value_equal(source, declaration, "block"): style.display = 2
                elif not css_value_equal(source, declaration, "inline"): return Err(95 as i32)
        field += 1
    return Ok(4)

unsafe fn css_emit_word(context: ptr<CssLayoutContext>, cursor: ptr<CssFlowCursor>, node_index: i64, decoded: ptr<char>, start: i64, length: i64) -> i64:
    if node_index < 0 or node_index >= context.style_count: return -22
    let color: i64 = context.styles[node_index].color_rgb
    if color < 0 or color > 16777215: return -22
    if length <= 0 or start < 0 or length > HTML_DOCUMENT_LIMIT - start: return -22
    if cursor.width < 1 or cursor.x < cursor.origin_x or cursor.x - cursor.origin_x > cursor.width: return -22
    if length > 357913941: return -22
    if cursor.width > 357913941: return -22
    let word_width: i64 = utf8_count(decoded + start, length) * 6
    let space_width: i64 = 0
    if cursor.pending_space and cursor.occupied: space_width = 6
    let remaining: i64 = cursor.width - (cursor.x - cursor.origin_x)
    let wrap_word: bool = cursor.occupied and (space_width > remaining or word_width > remaining - space_width)
    if wrap_word: space_width = 0
    if context.fragment_count < 0 or context.fragment_count > context.fragment_capacity or context.fragment_count > CSS_FRAGMENT_LIMIT or context.text_length < 0 or context.text_length > context.text_capacity: return -22
    let needed_fragments: i64 = 1
    let needed_text: i64 = length
    if cursor.pending_space and cursor.occupied and not wrap_word:
        needed_fragments += 1
        needed_text += 1
    if needed_fragments > context.fragment_capacity - context.fragment_count or needed_fragments > CSS_FRAGMENT_LIMIT - context.fragment_count: return -7
    if needed_text > context.text_capacity - context.text_length: return -7
    if word_width > 9223372036854775807 - space_width: return -22
    let advance: i64 = word_width + space_width
    if cursor.x > 9223372036854775807 - advance: return -22
    if wrap_word and cursor.y > 9223372036854775807 - 16: return -22
    if wrap_word:
        cursor.x = cursor.origin_x
        cursor.y += 16
        cursor.occupied = false
        cursor.pending_space = false
    if cursor.pending_space and cursor.occupied:
        context.text_bytes[context.text_length] = ' '
        context.fragments[context.fragment_count].node_index = node_index
        context.fragments[context.fragment_count].pseudo = 0
        context.fragments[context.fragment_count].paint_after = 0
        context.fragments[context.fragment_count].byte_start = context.text_length
        context.fragments[context.fragment_count].byte_length = 1
        context.fragments[context.fragment_count].x = cursor.x
        context.fragments[context.fragment_count].y = cursor.y
        context.fragments[context.fragment_count].color_rgb = color
        context.fragments[context.fragment_count].clip_x = cursor.origin_x
        context.fragments[context.fragment_count].clip_y = cursor.origin_y
        context.fragments[context.fragment_count].clip_width = cursor.width
        context.fragments[context.fragment_count].clip_height = 2147483647
        context.fragments[context.fragment_count].advance = 0
        context.fragments[context.fragment_count].line_height = 0
        context.fragments[context.fragment_count].baseline = 0
        context.fragments[context.fragment_count].image_edges = CssImageEdges(0 as i16, 0 as i16, 0 as i16, 0 as i16)
        context.text_length += 1
        context.fragment_count += 1
        cursor.x += 6
    let i: i64 = 0
    while i < length:
        context.text_bytes[context.text_length + i] = decoded[start + i]
        i += 1
    context.fragments[context.fragment_count].node_index = node_index
    context.fragments[context.fragment_count].pseudo = 0
    context.fragments[context.fragment_count].paint_after = 0
    context.fragments[context.fragment_count].byte_start = context.text_length
    context.fragments[context.fragment_count].byte_length = length
    context.fragments[context.fragment_count].x = cursor.x
    context.fragments[context.fragment_count].y = cursor.y
    context.fragments[context.fragment_count].color_rgb = color
    context.fragments[context.fragment_count].clip_x = cursor.origin_x
    context.fragments[context.fragment_count].clip_y = cursor.origin_y
    context.fragments[context.fragment_count].clip_width = cursor.width
    context.fragments[context.fragment_count].clip_height = 2147483647
    context.fragments[context.fragment_count].advance = 0
    context.fragments[context.fragment_count].line_height = 0
    context.fragments[context.fragment_count].baseline = 0
    context.fragments[context.fragment_count].image_edges = CssImageEdges(0 as i16, 0 as i16, 0 as i16, 0 as i16)
    context.text_length += length
    context.fragment_count += 1
    # shortcut: clip words wider than the viewport until character-level wrapping is implemented.
    cursor.x += min(word_width, cursor.width - (cursor.x - cursor.origin_x))
    cursor.pending_space = false
    cursor.occupied = true
    return 0

unsafe fn css_hide_subtree(context: ptr<CssLayoutContext>, parent_index: i64, depth: i64) -> i64:
    if depth > 128: return -22
    let nodes: ptr<HtmlNode> = context.nodes
    let boxes: ptr<CssLayoutBox> = context.boxes
    let child: i64 = nodes[parent_index].first_child
    let steps: i64 = 0
    while child >= 0:
        if steps >= context.node_count or child >= context.node_count or nodes[child].parent != parent_index: return -22
        let next: i64 = nodes[child].next_sibling
        if next >= context.node_count: return -22
        boxes[child].hidden = true
        let status: i64 = css_hide_subtree(context, child, depth + 1)
        if status < 0: return status
        child = next
        steps += 1
    return 0

unsafe fn css_legacy_hide(context: ptr<CssLayoutContext>, parent_index: i64, depth: i64) -> i64:
    if depth > 128: return -22
    let child: i64 = context.nodes[parent_index].first_child
    let steps: i64 = 0
    while child >= 0:
        if steps >= context.node_count or child >= context.node_count: return -22
        context.boxes[child].hidden = true
        let next: i64 = context.nodes[child].next_sibling
        let status: i64 = css_legacy_hide(context, child, depth + 1)
        if status < 0: return status
        child = next
        steps += 1
    return 0

struct CssTextScratch:
    data: ptr<char>
    capacity: i64
    source_length: i64
    overrides: ptr<CssTextOverrides>

const CSS_TEXT_OVERRIDE_LIMIT: i64 = 64
const CSS_OVERRIDE_BYTES: i64 = 4096

struct CssTextOverride:
    node: i64
    length: i64
    text: [4096]char

struct CssTextOverrides:
    count: i64
    total: i64
    entries: [64]CssTextOverride

unsafe fn css_text_override(overrides: ptr<CssTextOverrides>, node: i64) -> ptr<CssTextOverride>:
    if overrides == (0 as ptr<CssTextOverrides>): return 0 as ptr<CssTextOverride>
    let low: i64 = 0
    let high: i64 = overrides.count
    while low < high:
        let mid: i64 = (low + high) / 2
        let entry: ptr<CssTextOverride> = &overrides.entries[mid]
        if entry.node == node: return entry
        if entry.node < node: low = mid + 1
        else: high = mid
    return 0 as ptr<CssTextOverride>

unsafe fn css_flow_text(context: ptr<CssLayoutContext>, cursor: ptr<CssFlowCursor>, node: i64, decoded: ptr<char>, length: i64) -> i64:
    let pos: i64 = 0
    while pos < length:
        while pos < length and css_space(decoded[pos]):
            cursor.pending_space = true
            pos += 1
        if pos >= length: break
        let start: i64 = pos
        while pos < length and not css_space(decoded[pos]): pos += 1
        let emit: i64 = css_emit_word(context, cursor, node, decoded, start, pos - start)
        if emit < 0: return emit
    return 0

unsafe fn css_flow_list(context: ptr<CssLayoutContext>, parent_index: i64, cursor: ptr<CssFlowCursor>, depth: i64, scratch: ptr<CssTextScratch>) -> i64:
    if depth > 128: return -22
    let override: ptr<CssTextOverride> = css_text_override(scratch.overrides, parent_index)
    if override != (0 as ptr<CssTextOverride>):
        let hidden: i64 = css_hide_subtree(context, parent_index, depth)
        if hidden < 0: return hidden
        return css_flow_text(context, cursor, parent_index, &override.text[0], override.length)
    let nodes: ptr<HtmlNode> = context.nodes
    let styles: ptr<CssResolvedStyle> = context.styles
    let boxes: ptr<CssLayoutBox> = context.boxes
    let child: i64 = nodes[parent_index].first_child
    let steps: i64 = 0
    while child >= 0:
        if steps >= context.node_count or child >= context.node_count: return -22
        if nodes[child].parent != parent_index: return -22
        let next: i64 = nodes[child].next_sibling
        if next >= context.node_count: return -22
        if styles[child].display != 0 and not boxes[parent_index].hidden:
            boxes[child].hidden = false
            let child_display: i64 = styles[child].display
            if parent_index == 0 and child_display == 1:
                child_display = 2
            if nodes[child].kind == HTML_TEXT_NODE:
                let decoded: ptr<char> = scratch.data
                let length: i64 = html_decode_text_range(context.html_source as ptr<char>, scratch.source_length, &nodes[child], 0, decoded, scratch.capacity)
                if length < 0: return length
                let emit: i64 = css_flow_text(context, cursor, child, decoded, length)
                if emit < 0: return emit
            elif nodes[child].kind == HTML_ELEMENT and child_display == 1:
                let first_fragment: i64 = context.fragment_count
                boxes[child].y = cursor.y
                let status: i64 = css_flow_list(context, child, cursor, depth + 1, scratch)
                if status < 0: return status
                if context.fragment_count > first_fragment: boxes[child].y = context.fragments[first_fragment].y
            elif nodes[child].kind == HTML_ELEMENT and child_display == 2:
                if cursor.occupied:
                    if cursor.y > 9223372036854775807 - 16: return -22
                    cursor.y += 16
                    cursor.x = cursor.origin_x
                    cursor.occupied = false
                    cursor.pending_space = false
                let margin: i64 = styles[child].margin_px
                if margin < 0 or cursor.width < 1: return -22
                margin = min(margin, (cursor.width - 1) / 2)
                let bx: i64 = cursor.origin_x + margin
                let by: i64 = cursor.y + margin
                if bx < cursor.origin_x or by < cursor.y: return -22
                boxes[child] = CssLayoutBox(bx, by, cursor.width - margin * 2, 0, false)
                let block_cursor: CssFlowCursor = CssFlowCursor(bx, by, boxes[child].width, bx, by, 16, false, false)
                let status: i64 = css_flow_list(context, child, &block_cursor, depth + 1, scratch)
                if status < 0: return status
                let block_height: i64 = block_cursor.y - by
                if block_cursor.occupied: block_height += 16
                if margin > (9223372036854775807 - block_height) / 2: return -22
                block_height += margin * 2
                boxes[child].height = block_height
                cursor.y = by + block_height + margin
                if cursor.y < by: return -22
                cursor.x = cursor.origin_x
                cursor.occupied = false
                cursor.pending_space = false
            else:
                boxes[child].hidden = true
        else:
            boxes[child].hidden = true
            let hide_status: i64 = css_hide_subtree(context, child, depth + 1)
            if hide_status < 0: return hide_status
        child = next
        steps += 1
    return 0

unsafe fn css_layout_blocks(context: ptr<CssLayoutContext>) -> Result<i64, i32>:
    return css_layout_text(context, 0 as ptr<CssTextOverrides>)

unsafe fn css_layout_text(context: ptr<CssLayoutContext>, overrides: ptr<CssTextOverrides>) -> Result<i64, i32>:
    let nodes: ptr<HtmlNode> = context.nodes
    let node_count: i64 = context.node_count
    let styles: ptr<CssResolvedStyle> = context.styles
    let boxes: ptr<CssLayoutBox> = context.boxes
    if node_count < 1 or node_count > HTML_NODE_LIMIT or context.style_count != node_count or context.box_capacity < node_count or context.viewport_width < 1 or context.viewport_width > 357913941: return Err(22 as i32)
    let flow_enabled: bool = context.flow_enabled
    if flow_enabled and (context.fragments == (0 as ptr<CssFlowFragment>) or context.text_bytes == (0 as ptr<char>) or context.fragment_capacity < 1 or context.fragment_capacity > CSS_FRAGMENT_LIMIT or context.text_capacity < 1 or context.text_capacity > HTML_DOCUMENT_LIMIT): return Err(22 as i32)
    context.fragment_count = 0
    context.text_length = 0
    if not flow_enabled:
        let i: i64 = 0
        while i < node_count:
            boxes[i] = CssLayoutBox(0, 0, 0, 0, false)
            if nodes[i].parent < -1 or nodes[i].parent >= node_count or nodes[i].parent == i: return Err(22 as i32)
            i += 1
        boxes[0] = CssLayoutBox(0, 0, context.viewport_width, 0, false)
        let y: i64 = 0
        i = 1
        while i < node_count:
            if nodes[i].kind == HTML_ELEMENT and styles[i].display != 0:
                if styles[i].display == 2:
                    let margin: i64 = styles[i].margin_px
                    if margin < 0 or margin > (2147483647 - context.viewport_width) / 2: return Err(22 as i32)
                    y += margin
                    boxes[i] = CssLayoutBox(margin, y, context.viewport_width - margin * 2, 16, false)
                    y += 16 + margin
                else:
                    boxes[i] = CssLayoutBox(0, y, context.viewport_width, 16, false)
            else:
                boxes[i] = CssLayoutBox(0, y, context.viewport_width, 16, true)
                let hide_status: i64 = css_legacy_hide(context, i, 0)
                if hide_status < 0: return Err((0 - hide_status) as i32)
            i += 1
        boxes[0].height = y
        return Ok(node_count)
    let i: i64 = 0
    let source_length: i64 = __volt_strlen(context.html_source)
    if source_length > HTML_DOCUMENT_LIMIT: return Err(7 as i32)
    let max_text_length: i64 = 0
    while i < node_count:
        boxes[i] = CssLayoutBox(0, 0, 0, 0, false)
        if nodes[i].parent < -1 or nodes[i].parent >= node_count or nodes[i].parent == i: return Err(22 as i32)
        if nodes[i].kind == HTML_TEXT_NODE:
            let length: i64 = nodes[i].text_length
            if length < 0 or length > source_length: return Err(22 as i32)
            max_text_length = max(max_text_length, length)
        i += 1
    let decoded: Buffer<char>
    defer buffer_free(&decoded)
    let allocated: i64 = buffer_reserve(&decoded, max_text_length + 1)
    if allocated < 0: return Err((0 - allocated) as i32)
    let scratch: CssTextScratch = CssTextScratch(buffer_data(&decoded), max_text_length + 1, source_length, overrides)
    boxes[0] = CssLayoutBox(0, 0, context.viewport_width, 0, false)
    let root_cursor: CssFlowCursor = CssFlowCursor(0, 0, context.viewport_width, 0, 0, 16, false, false)
    let status: i64 = css_flow_list(context, 0, &root_cursor, 0, &scratch)
    if status < 0: return Err((0 - status) as i32)
    if root_cursor.occupied:
        if root_cursor.y > 9223372036854775807 - 16: return Err(22 as i32)
        root_cursor.y += 16
    boxes[0].height = root_cursor.y
    return Ok(node_count)

unsafe fn css_collect_inline_styles(html_source: string, nodes: ptr<HtmlNode>, node_count: i64, out: ptr<char>, capacity: i64) -> i64:
    if node_count < 1 or node_count > HTML_NODE_LIMIT or capacity < 1 or capacity > CSS_STYLESHEET_LIMIT + 1: return -22
    let source_length: i64 = __volt_strlen(html_source)
    let written: i64 = 0
    let i: i64 = 1
    while i < node_count:
        if nodes[i].kind == HTML_TEXT_NODE:
            let parent: i64 = nodes[i].parent
            if parent > 0 and parent < node_count and nodes[parent].kind == HTML_ELEMENT and html_name_equal(html_source, &nodes[parent], "style"):
                if nodes[i].text_start < 0 or nodes[i].text_length < 0 or nodes[i].text_start > source_length or nodes[i].text_length > source_length - nodes[i].text_start: return -22
                if nodes[i].text_length > capacity - written - 2: return -7
                let source: ptr<char> = html_source as ptr<char>
                let j: i64 = 0
                while j < nodes[i].text_length:
                    out[written + j] = source[nodes[i].text_start + j]
                    j += 1
                written += nodes[i].text_length
                out[written] = '\n'
                written += 1
        i += 1
    out[written] = '\0'
    return written

unsafe fn css_prepare_document(context: ptr<CssDocumentContext>) -> Result<i64, i32>:
    return css_prepare_document_mode(context, false)

unsafe fn css_prepare_document_mode(context: ptr<CssDocumentContext>, skip_unsupported: bool) -> Result<i64, i32>:
    css_prepare_styles(context, skip_unsupported)?
    return css_layout_blocks(context.layout)

unsafe fn css_prepare_styles(context: ptr<CssDocumentContext>, skip_unsupported: bool) -> Result<i64, i32>:
    if context.cascade.node_count < 1 or context.cascade.node_count > HTML_NODE_LIMIT or context.style_capacity < context.cascade.node_count: return Err(22 as i32)
    let lengths: CssSourceLengths = CssSourceLengths(__volt_strlen(context.cascade.css_source), __volt_strlen(context.cascade.html_source))
    let node_index: i64 = 0
    while node_index < context.cascade.node_count:
        let parent: i64 = context.cascade.nodes[node_index].parent
        if node_index == 0:
            if parent != -1: return Err(22 as i32)
        elif parent < 0 or parent >= node_index:
            return Err(22 as i32)
        context.cascade.node_index = node_index
        let inherited_color: i64 = 0
        if parent >= 0: inherited_color = context.styles[parent].color_rgb
        if context.cascade.nodes[node_index].kind == HTML_ELEMENT:
            css_resolve_supported(context.cascade, &context.styles[node_index], skip_unsupported, inherited_color, &lengths)?
        else:
            context.styles[node_index] = CssResolvedStyle(inherited_color, -1, 0, 1)
        node_index += 1
    context.layout.nodes = context.cascade.nodes
    context.layout.node_count = context.cascade.node_count
    context.layout.styles = context.styles
    context.layout.style_count = context.cascade.node_count
    context.layout.html_source = context.cascade.html_source
    return Ok(context.layout.node_count)

# EOF inside an unfinished rule cannot discard fully parsed rules from the same sheet.
fn css_parse_tail(rule_count: i64) -> i64:
    if rule_count == 0: return -22
    return rule_count

# Parses simple selector blocks. Returns rule count or a negative errno-like code.
unsafe fn css_parse(source: string, buffers: ptr<CssBuffers>) -> i64:
    if buffers.rule_capacity < 0 or buffers.rule_capacity > 1024 or buffers.selector_capacity < 0 or buffers.selector_capacity > 4096 or buffers.declaration_capacity < 0 or buffers.declaration_capacity > 8192: return -22
    let length: i64 = __volt_strlen(source)
    if length > CSS_STYLESHEET_LIMIT: return -7
    let counts: CssParseCounts
    let layers: Buffer<CssLayer>
    defer buffer_free(&layers)
    let disabled: fnptr<(ptr<char>, i64, i64) -> i64>
    let p: ptr<char> = source as ptr<char>
    let count: i64 = css_parse_range(p, 0, length, buffers, &counts, false, disabled, &layers, 0, 0 as ptr<Buffer<CssKeyframesRange>>, 0, 0 as ptr<Buffer<CssMediaNode>>)
    if count >= 0:
        let ranks: [1025]i64
        css_rank_layers(p, &layers, 0 as ptr<i8>, buffers.rules, count, &ranks[0])
    return count

struct CssParseCounts:
    rule_count: i64
    selector_count: i64
    declaration_count: i64

struct CssMediaRange:
    min_width: i64
    max_width: i64
    min_height: i64
    max_height: i64
    orientation: i64  # 1: landscape, 2: portrait, 3: contradictory nested conditions.

fn css_all_media() -> CssMediaRange:
    return CssMediaRange(0, 100000, 0, 100000, 0)

fn css_media_range_matches(bounds: CssMediaRange, width: i64, height: i64) -> bool:
    if width < bounds.min_width or width > bounds.max_width or height < bounds.min_height or height > bounds.max_height: return false
    if bounds.orientation == 1: return width > height
    if bounds.orientation == 2: return width <= height
    return bounds.orientation == 0

struct CssGroup:
    end: i64
    media: i64
    layer: i64
    media_offset: i64
    rules: i64
    layers: i64
    keyframes: i64

const CSS_KEYFRAMES_LIMIT: i64 = 64

struct CssKeyframesRange:
    name_start: i64
    opening: i64
    close: i64
    media: i64
    layer: i64

# Keep layer occurrences in source order so conditional ones can be filtered before ranking.
struct CssLayer:
    parent: i64
    start: i64
    length: i64
    media: i64

unsafe fn css_layer_record(layers: ptr<Buffer<CssLayer>>, parent: i64, start: i64, length: i64, media: i64) -> i64:
    let count: i64 = buffer_len(layers)
    if count >= CSS_LAYER_LIMIT: return -7
    let status: i64 = buffer_push(layers, CssLayer(parent, start, length, media))
    if status < 0: return status
    return count + 1

unsafe fn css_layer_prelude(p: ptr<char>, start: i64, end: i64, parent: i64, block: bool, media: i64, layers: ptr<Buffer<CssLayer>>) -> i64:
    start = css_trivia(p, start, end)
    if start < 0: return -22
    let depth: i64 = 0
    let ancestor: i64 = parent
    while ancestor > 0:
        depth += 1
        ancestor = buffer_data(layers)[ancestor - 1].parent
    if start == end:
        if not block or depth == CSS_LAYER_DEPTH: return -22
        return css_layer_record(layers, parent, start, 0, media)
    # Validate the full list before recording any prefixes. CSS escapes are not supported here.
    for pass in 0..2:
        let at: i64 = start
        let owner: i64 = parent
        let nesting: i64 = depth
        while true:
            if nesting == CSS_LAYER_DEPTH or not css_ident_start(p, at, end): return -22
            let name: i64 = at
            while at < end and css_ident_byte(p[at]): at += 1
            let length: i64 = at - name
            let source: string = p as string
            if css_range_equal(source, name, length, "initial") or css_range_equal(source, name, length, "inherit") or css_range_equal(source, name, length, "unset") or css_range_equal(source, name, length, "revert") or css_range_equal(source, name, length, "revert-layer"): return -22
            if pass == 1:
                owner = css_layer_record(layers, owner, name, length, media)
                if owner < 0: return owner
            while css_skip_comment(p, &at, end) > 0: continue
            if at < end and p[at] == '.':
                at += 1
                while css_skip_comment(p, &at, end) > 0: continue
                nesting += 1
                continue
            at = css_trivia(p, at, end)
            if at == end:
                if pass == 1: return owner
                break
            if at < 0 or block or p[at] != ',': return -22
            at = css_trivia(p, at + 1, end)
            if at < 0: return -22
            nesting = depth
            owner = parent
    return -22

struct CssLayerOrder:
    owner: i64
    first_child: i64
    next: i64
    rank: i64

# Normal declarations directly in a layer come after all its nested layers.
unsafe fn css_layer_postorder(order: ptr<CssLayerOrder>, id: i64, rank: i64) -> i64:
    let child: i64 = order[id].first_child
    while child > 0:
        rank = css_layer_postorder(order, child, rank)
        child = order[child].next
    order[id].rank = rank
    return rank + 1

unsafe fn css_rank_layers(p: ptr<char>, layers: ptr<Buffer<CssLayer>>, states: ptr<i8>, rules: ptr<CssRule>, rule_count: i64, ranks: ptr<i64>):
    let count: i64 = buffer_len(layers)
    if count == 0: return
    let events: ptr<CssLayer> = buffer_data(layers)
    let order: [1025]CssLayerOrder  # CSS_LAYER_LIMIT plus the unlayered root.
    for i in 1..count + 1:
        let event: ptr<CssLayer> = &events[i - 1]
        if not css_media_matches(states, event.media): continue
        let parent: i64 = order[event.parent].owner
        let sibling: ptr<i64> = &order[parent].first_child
        while sibling[0] > 0:
            let previous: ptr<CssLayer> = &events[sibling[0] - 1]
            if event.length > 0 and event.length == previous.length and css_bytes_equal(p + event.start, p + previous.start, event.length, false): break
            sibling = &order[sibling[0]].next
        if sibling[0] == 0: sibling[0] = i
        order[i].owner = sibling[0]
    css_layer_postorder(&order[0], 0, 1)
    for i in 1..count + 1:
        if order[i].owner > 0: ranks[i] = order[order[i].owner].rank
    for i in 0..rule_count:
        rules[i].layer_order = ranks[rules[i].layer]

const CSS_MEDIA_WIDTH: i64 = -1
const CSS_MEDIA_HEIGHT: i64 = -2
const CSS_MEDIA_BAD: i64 = -3
const CSS_MEDIA_NEGATIVE: i64 = 200004
const CSS_MEDIA_SCALE: i64 = 1000000000

struct CssMediaNumber:
    magnitude: i64
    sign: i64
    tail: bool

unsafe fn css_media_number(p: ptr<char>, at: ptr<i64>, end: i64, decimal: bool, ratio: bool) -> CssMediaNumber:
    let sign: i64 = 1
    if at[0] < end:
        if p[at[0]] == '-': sign = -1
        if p[at[0]] == '-' or p[at[0]] == '+': at[0] += 1
    let first: i64 = at[0]
    let magnitude: i64 = 0
    while at[0] < end and p[at[0]] >= '0' and p[at[0]] <= '9':
        magnitude = magnitude * 10 + p[at[0]] as i64 - 48
        if ratio:
            # Keep the same scale for both ratio terms; never clamp them separately.
            if magnitude > 1000000000: return CssMediaNumber(0, 0, false)
        else: magnitude = min(1000000, magnitude)
        at[0] += 1
    let tail: bool = false
    if decimal:
        magnitude *= CSS_MEDIA_SCALE
        if at[0] < end and p[at[0]] == '.':
            at[0] += 1
            let digits: i64 = at[0]
            let place: i64 = CSS_MEDIA_SCALE / 10
            while at[0] < end and p[at[0]] >= '0' and p[at[0]] <= '9':
                let digit: i64 = p[at[0]] as i64 - 48
                magnitude += digit * place
                if place == 0 and digit != 0: tail = true
                place /= 10
                at[0] += 1
            if digits == at[0]: return CssMediaNumber(0, 0, false)
    if first == at[0]: return CssMediaNumber(0, 0, false)
    return CssMediaNumber(magnitude, sign, tail)

# Nonnegative terms pack the whole pixels and whether the fraction is nonzero.
# That preserves strict and inclusive comparisons on the integer viewport grid.
unsafe fn css_media_term(p: ptr<char>, at: ptr<i64>, end: i64) -> i64:
    let start: i64 = at[0]
    if css_ident_start(p, start, end):
        while at[0] < end and css_ident_byte(p[at[0]]): at[0] += 1
        if css_range_equal(p as string, start, at[0] - start, "width"): return CSS_MEDIA_WIDTH
        if css_range_equal(p as string, start, at[0] - start, "height"): return CSS_MEDIA_HEIGHT
        return CSS_MEDIA_BAD
    let number: CssMediaNumber = css_media_number(p, at, end, true, false)
    if number.sign == 0: return CSS_MEDIA_BAD
    let unit: i64 = at[0]
    while at[0] < end and css_ident_byte(p[at[0]]): at[0] += 1
    let name: string = p as string
    let length: i64 = at[0] - unit
    if length == 0:
        if number.magnitude != 0 or number.tail: return CSS_MEDIA_BAD
        return 0
    let ratio: CssUnitRatio = css_absolute_unit(name, unit, length)
    if css_range_equal(name, unit, length, "em") or css_range_equal(name, unit, length, "rem"):
        # Relative media lengths use the initial 16px font, not the document root style.
        ratio.numerator = 16
    if ratio.numerator == 0: return CSS_MEDIA_BAD
    let pixels: i64 = number.magnitude * ratio.numerator
    let divisor: i64 = CSS_MEDIA_SCALE * ratio.denominator
    let whole: i64 = min(100001, pixels / divisor)
    let packed: i64 = whole * 2
    if number.tail or pixels % divisor != 0: packed += 1
    if number.sign < 0 and packed > 0: return CSS_MEDIA_NEGATIVE
    return packed

# Operator sign indicates its direction; magnitude two means a strict inequality.
unsafe fn css_media_operator(p: ptr<char>, at: ptr<i64>, end: i64) -> i64:
    if at[0] >= end: return 3
    let token: char = p[at[0]]
    if token != '<' and token != '>' and token != '=': return 3
    at[0] += 1
    if token == '=': return 0
    let sign: i64 = 1
    if token == '<': sign = -1
    if at[0] < end and p[at[0]] == '=':
        at[0] += 1
        return sign
    return sign * 2

unsafe fn css_media_compare(bounds: ptr<CssMediaRange>, left: i64, op: i64, right: i64) -> bool:
    if left >= 0:
        if right >= 0: return false
        return css_media_compare(bounds, right, 0 - op, left)
    if right < 0 or left == CSS_MEDIA_BAD: return false
    if right >= CSS_MEDIA_NEGATIVE:
        # Width and height are never negative.
        if op <= 0:
            bounds.max_width = -1
        return true
    let value: i64 = right / 2
    let fraction: bool = right % 2 != 0
    let lower: i64 = value
    let upper: i64 = value
    if fraction or op == 2: lower += 1
    if not fraction and op == -2: upper -= 1
    if left == CSS_MEDIA_WIDTH:
        if op >= 0: bounds.min_width = max(bounds.min_width, lower)
        if op <= 0: bounds.max_width = min(bounds.max_width, upper)
    else:
        if op >= 0: bounds.min_height = max(bounds.min_height, lower)
        if op <= 0: bounds.max_height = min(bounds.max_height, upper)
    return true

unsafe fn css_media_feature(p: ptr<char>, start: i64, end: i64, bounds: ptr<CssMediaRange>) -> bool:
    start = css_trivia(p, start, end)
    if start < 0 or start == end: return false
    let source: string = p as string
    let name: i64 = start
    while name < end and css_ident_byte(p[name]): name += 1
    let at: i64 = css_trivia(p, name, end)
    if at < 0: return false
    if name > start and at < end and p[at] == ':':
        let length: i64 = name - start
        at = css_trivia(p, at + 1, end)
        if at < 0 or at == end: return false
        if css_range_equal(source, start, length, "orientation"):
            let stop: i64 = at
            while stop < end and css_ident_byte(p[stop]): stop += 1
            if css_trivia(p, stop, end) != end: return false
            if css_range_equal(source, at, stop - at, "landscape"): bounds.orientation |= 1
            elif css_range_equal(source, at, stop - at, "portrait"): bounds.orientation |= 2
            else: return false
            return true
        let axis: i64 = CSS_MEDIA_WIDTH
        let op: i64 = 0
        if css_range_equal(source, start, length, "min-width"): op = 1
        elif css_range_equal(source, start, length, "max-width"): op = -1
        elif css_range_equal(source, start, length, "min-height"):
            axis = CSS_MEDIA_HEIGHT
            op = 1
        elif css_range_equal(source, start, length, "max-height"):
            axis = CSS_MEDIA_HEIGHT
            op = -1
        elif css_range_equal(source, start, length, "height"): axis = CSS_MEDIA_HEIGHT
        elif not css_range_equal(source, start, length, "width"): return false
        let value: i64 = css_media_term(p, &at, end)
        return value >= 0 and css_trivia(p, at, end) == end and css_media_compare(bounds, axis, op, value)
    at = start
    let left: i64 = css_media_term(p, &at, end)
    if left == CSS_MEDIA_BAD: return false
    at = css_trivia(p, at, end)
    if at < 0: return false
    if at == end: return left < 0 and css_media_compare(bounds, left, 2, 0)
    let op: i64 = css_media_operator(p, &at, end)
    if op == 3: return false
    at = css_trivia(p, at, end)
    if at < 0: return false
    let right: i64 = css_media_term(p, &at, end)
    if right == CSS_MEDIA_BAD or not css_media_compare(bounds, left, op, right): return false
    at = css_trivia(p, at, end)
    if at < 0: return false
    if at == end: return true
    let second: i64 = css_media_operator(p, &at, end)
    if left < 0 or right >= 0 or second == 3 or op * second <= 0: return false
    at = css_trivia(p, at, end)
    if at < 0: return false
    let last: i64 = css_media_term(p, &at, end)
    return last >= 0 and css_trivia(p, at, end) == end and css_media_compare(bounds, right, second, last)

const CSS_MEDIA_TRUE: i64 = 0
const CSS_MEDIA_FALSE: i64 = -1
const CSS_MEDIA_UNKNOWN: i64 = -2
const CSS_MEDIA_INVALID: i64 = -3
const CSS_MEDIA_TOO_DEEP: i64 = -4
const CSS_MEDIA_LIMIT: i64 = 4096

const CSS_MEDIA_RANGE: i64 = 0
const CSS_MEDIA_AND: i64 = 1
const CSS_MEDIA_OR: i64 = 2
const CSS_MEDIA_NOT: i64 = 3
const CSS_MEDIA_RATIO: i64 = 4

struct CssMediaNode:
    kind: i64
    left: i64
    right: i64
    bounds: CssMediaRange
    operator: i64

unsafe fn css_media_push(nodes: ptr<Buffer<CssMediaNode>>, node: CssMediaNode) -> i64:
    let count: i64 = buffer_len(nodes)
    if count == CSS_MEDIA_LIMIT: return -7
    let status: i64 = buffer_push(nodes, node)
    if status < 0: return status
    return count + 1

unsafe fn css_media_join(nodes: ptr<Buffer<CssMediaNode>>, kind: i64, left: i64, right: i64) -> i64:
    if left <= CSS_MEDIA_INVALID: return left
    if right <= CSS_MEDIA_INVALID: return right
    if kind == CSS_MEDIA_AND:
        if left == CSS_MEDIA_FALSE or right == CSS_MEDIA_TRUE: return left
        if right == CSS_MEDIA_FALSE or left == CSS_MEDIA_TRUE: return right
    elif kind == CSS_MEDIA_OR:
        if left == CSS_MEDIA_TRUE or right == CSS_MEDIA_FALSE: return left
        if right == CSS_MEDIA_TRUE or left == CSS_MEDIA_FALSE: return right
    elif left <= 0:
        if left == CSS_MEDIA_UNKNOWN: return left
        if left == CSS_MEDIA_TRUE: return CSS_MEDIA_FALSE
        return CSS_MEDIA_TRUE
    if kind != CSS_MEDIA_NOT and left == right: return left
    return css_media_push(nodes, CssMediaNode(kind, left, right, css_all_media(), 0))

unsafe fn css_media_state(states: ptr<i8>, id: i64) -> i64:
    if id == CSS_MEDIA_TRUE: return 1
    if id == CSS_MEDIA_UNKNOWN: return -1
    if id < 0: return 0
    return states[id - 1] as i64

unsafe fn css_media_matches(states: ptr<i8>, id: i64) -> bool:
    return css_media_state(states, id) == 1

unsafe fn css_media_evaluate(nodes: ptr<Buffer<CssMediaNode>>, states: ptr<i8>, width: i64, height: i64):
    let tree: ptr<CssMediaNode> = buffer_data(nodes)
    for i in 0..buffer_len(nodes):
        let node: ptr<CssMediaNode> = &tree[i]
        let result: i64 = 0
        if node.kind == CSS_MEDIA_RANGE:
            if css_media_range_matches(node.bounds, width, height): result = 1
        elif node.kind == CSS_MEDIA_RATIO:
            if node.right <= 9223372036854775807 / max(1, width) and node.left <= 9223372036854775807 / max(1, height):
                if css_media_compare_values(width * node.right, node.operator, height * node.left): result = 1
            else:
                let left: f64 = (width as f64) * (node.right as f64)
                let right: f64 = (height as f64) * (node.left as f64)
                let order: i64 = 0
                if left < right: order = -1
                elif left > right: order = 1
                if css_media_compare_values(order, node.operator, 0): result = 1
        else:
            let left: i64 = css_media_state(states, node.left)
            let right: i64 = css_media_state(states, node.right)
            if node.kind == CSS_MEDIA_NOT:
                result = left
                if left >= 0: result = 1 - left
            elif node.kind == CSS_MEDIA_AND:
                if left != 0 and right != 0:
                    if left > 0 and right > 0: result = 1
                    else: result = -1
            elif left > 0 or right > 0: result = 1
            elif left < 0 or right < 0: result = -1
        states[i] = result as i8

unsafe fn css_media_word(p: ptr<char>, at: i64, end: i64) -> i64:
    while at < end and css_ident_byte(p[at]): at += 1
    return at

fn css_media_compare_values(left: i64, op: i64, right: i64) -> bool:
    if op == -2: return left < right
    if op == -1: return left <= right
    if op == 1: return left >= right
    if op == 2: return left > right
    return left == right

unsafe fn css_media_named_feature(p: ptr<char>, first: i64, end: i64, nodes: ptr<Buffer<CssMediaNode>>) -> i64:
    let name: i64 = css_trivia(p, first, end)
    if name < 0: return CSS_MEDIA_INVALID
    let stop: i64 = css_media_word(p, name, end)
    let at: i64 = css_trivia(p, stop, end)
    if at < 0: return CSS_MEDIA_INVALID
    let op: i64 = 0
    let source: string = p as string
    let size: i64 = stop - name
    if at == end and css_range_equal(source, name, size, "orientation"): return CSS_MEDIA_TRUE
    if size > 4 and css_range_equal(source, name, 4, "min-"): op = 1
    if size > 4 and css_range_equal(source, name, 4, "max-"): op = -1
    if op != 0: name += 4
    let depth: i64 = -1
    if css_range_equal(source, name, stop - name, "color"): depth = 8
    elif css_range_equal(source, name, stop - name, "monochrome") or css_range_equal(source, name, stop - name, "color-index"): depth = 0
    if depth >= 0:
        if at == end and op == 0:
            if depth > 0: return CSS_MEDIA_TRUE
            return CSS_MEDIA_FALSE
        if at == end: return CSS_MEDIA_INVALID
        if p[at] == ':': at += 1
        elif op == 0:
            op = css_media_operator(p, &at, end)
            if op == 3: return CSS_MEDIA_INVALID
        else: return CSS_MEDIA_INVALID
        at = css_trivia(p, at, end)
        if at < 0: return CSS_MEDIA_INVALID
        let value: CssMediaNumber = css_media_number(p, &at, end, false, false)
        if value.sign == 0 or css_trivia(p, at, end) != end: return CSS_MEDIA_INVALID
        if css_media_compare_values(depth, op, value.sign * value.magnitude): return CSS_MEDIA_TRUE
        return CSS_MEDIA_FALSE
    if not css_range_equal(source, name, stop - name, "aspect-ratio"): return CSS_MEDIA_INVALID
    if at == end:
        if op == 0: return CSS_MEDIA_TRUE
        return CSS_MEDIA_INVALID
    if p[at] == ':': at += 1
    elif op == 0:
        op = css_media_operator(p, &at, end)
        if op == 3: return CSS_MEDIA_INVALID
    else: return CSS_MEDIA_INVALID
    at = css_trivia(p, at, end)
    if at < 0: return CSS_MEDIA_INVALID
    let numerator: CssMediaNumber = css_media_number(p, &at, end, true, true)
    if numerator.sign == 0 or (numerator.sign < 0 and (numerator.magnitude != 0 or numerator.tail)): return CSS_MEDIA_INVALID
    at = css_trivia(p, at, end)
    if at < 0: return CSS_MEDIA_INVALID
    let denominator: i64 = CSS_MEDIA_SCALE
    if at < end and p[at] == '/':
        at = css_trivia(p, at + 1, end)
        if at < 0: return CSS_MEDIA_INVALID
        let divisor: CssMediaNumber = css_media_number(p, &at, end, true, true)
        if divisor.sign == 0 or (divisor.sign < 0 and (divisor.magnitude != 0 or divisor.tail)): return CSS_MEDIA_INVALID
        denominator = divisor.magnitude
    if css_trivia(p, at, end) != end: return CSS_MEDIA_INVALID
    if denominator == 0:
        if op < 0: return CSS_MEDIA_TRUE
        return CSS_MEDIA_FALSE
    return css_media_push(nodes, CssMediaNode(CSS_MEDIA_RATIO, numerator.magnitude, denominator, css_all_media(), op))

unsafe fn css_media_atom(p: ptr<char>, at: ptr<i64>, end: i64, nodes: ptr<Buffer<CssMediaNode>>, depth: i64) -> i64:
    if at[0] >= end: return CSS_MEDIA_INVALID
    let start: i64 = at[0]
    let word: i64 = css_media_word(p, start, end)
    if word == end or p[word] != '(' or (word > start and not css_ident_start(p, start, end)): return CSS_MEDIA_INVALID
    let first: i64 = word + 1
    let close: i64 = first
    if css_scan_delimiter(p, &close, end, ')', ')', true) < 0 or close == end: return CSS_MEDIA_INVALID
    at[0] = css_trivia(p, close + 1, end)
    if at[0] < 0: return CSS_MEDIA_INVALID
    if word > start: return CSS_MEDIA_UNKNOWN  # <general-enclosed> function.
    let bounds: CssMediaRange = css_all_media()
    if css_media_feature(p, first, close, &bounds):
        if bounds.min_width > bounds.max_width or bounds.min_height > bounds.max_height: return CSS_MEDIA_FALSE
        return css_media_push(nodes, CssMediaNode(CSS_MEDIA_RANGE, 0, 0, bounds, 0))
    let named: i64 = css_media_named_feature(p, first, close, nodes)
    if named != CSS_MEDIA_INVALID: return named
    let inner: i64 = css_trivia(p, first, close)
    if inner < 0: return CSS_MEDIA_INVALID
    let before: i64 = nodes.storage.len
    let nested: i64 = css_media_condition(p, inner, close, nodes, depth + 1, true)
    if nested == CSS_MEDIA_INVALID:
        nodes.storage.len = before
        return CSS_MEDIA_UNKNOWN  # Other balanced syntax is general-enclosed, not false under negation.
    return nested

unsafe fn css_media_condition(p: ptr<char>, at: i64, end: i64, nodes: ptr<Buffer<CssMediaNode>>, depth: i64, allow_or: bool) -> i64:
    if depth >= 12: return CSS_MEDIA_TOO_DEEP
    if at < 0 or at >= end: return CSS_MEDIA_INVALID
    let source: string = p as string
    let word: i64 = css_media_word(p, at, end)
    let negated: bool = css_range_equal(source, at, word - at, "not") and word < end and p[word] != '('
    if negated:
        at = css_trivia(p, word, end)
        if at <= word: return CSS_MEDIA_INVALID
    let value: i64 = css_media_atom(p, &at, end, nodes, depth)
    if value <= CSS_MEDIA_INVALID: return value
    if negated:
        if at != end: return CSS_MEDIA_INVALID
        return css_media_join(nodes, CSS_MEDIA_NOT, value, 0)
    let join: i64 = 0
    while at < end:
        word = css_media_word(p, at, end)
        let op: i64 = 0
        if css_range_equal(source, at, word - at, "and"): op = CSS_MEDIA_AND
        elif allow_or and css_range_equal(source, at, word - at, "or"): op = CSS_MEDIA_OR
        if op == 0 or (join != 0 and join != op): return CSS_MEDIA_INVALID
        join = op
        at = css_trivia(p, word, end)
        if at <= word: return CSS_MEDIA_INVALID
        let right: i64 = css_media_atom(p, &at, end, nodes, depth)
        value = css_media_join(nodes, join, value, right)
        if value <= CSS_MEDIA_INVALID: return value
    return value

unsafe fn css_media_query(p: ptr<char>, at: i64, end: i64, nodes: ptr<Buffer<CssMediaNode>>) -> i64:
    if at >= end: return CSS_MEDIA_INVALID
    if not css_ident_start(p, at, end): return css_media_condition(p, at, end, nodes, 0, true)
    let source: string = p as string
    let word: i64 = css_media_word(p, at, end)
    if word < end and p[word] == '(': return css_media_condition(p, at, end, nodes, 0, true)
    let negated: bool = css_range_equal(source, at, word - at, "not")
    let only: bool = css_range_equal(source, at, word - at, "only")
    if negated or only:
        let next: i64 = css_trivia(p, word, end)
        if next <= word or next >= end: return CSS_MEDIA_INVALID
        let next_word: i64 = css_media_word(p, next, end)
        if negated and next_word < end and p[next_word] == '(':
            return css_media_condition(p, at, end, nodes, 0, true)
        at = next
        word = next_word
    let length: i64 = word - at
    if not css_ident_start(p, at, end) or css_range_equal(source, at, length, "and") or css_range_equal(source, at, length, "or") or css_range_equal(source, at, length, "not") or css_range_equal(source, at, length, "only") or css_range_equal(source, at, length, "layer"): return CSS_MEDIA_INVALID
    let value: i64 = CSS_MEDIA_FALSE
    if css_range_equal(source, at, length, "screen") or css_range_equal(source, at, length, "all"): value = CSS_MEDIA_TRUE
    at = css_trivia(p, word, end)
    if at < 0: return CSS_MEDIA_INVALID
    if at < end:
        word = css_media_word(p, at, end)
        if not css_range_equal(source, at, word - at, "and"): return CSS_MEDIA_INVALID
        at = css_trivia(p, word, end)
        if at <= word: return CSS_MEDIA_INVALID
        value = css_media_join(nodes, CSS_MEDIA_AND, value, css_media_condition(p, at, end, nodes, 0, false))
    if negated: return css_media_join(nodes, CSS_MEDIA_NOT, value, 0)
    return value

unsafe fn css_media_parse(p: ptr<char>, start: i64, end: i64, nodes: ptr<Buffer<CssMediaNode>>, parent: i64) -> i64:
    let first: i64 = css_trivia(p, start, end)
    if first == end: return parent
    if first < 0: return CSS_MEDIA_FALSE
    let saved: i64 = nodes.storage.len
    let result: i64 = CSS_MEDIA_FALSE
    while start <= end:
        let boundary: i64 = start
        if css_find_delimiter(p, &boundary, end, ',', ',') < 0: break
        let before: i64 = nodes.storage.len
        let at: i64 = css_trivia(p, start, boundary)
        let part: i64 = CSS_MEDIA_INVALID
        if at >= 0: part = css_media_query(p, at, boundary, nodes)
        if part == CSS_MEDIA_INVALID or part == CSS_MEDIA_TOO_DEEP: nodes.storage.len = before
        else: result = css_media_join(nodes, CSS_MEDIA_OR, result, part)
        if result <= CSS_MEDIA_INVALID: break
        start = boundary + 1
    result = css_media_join(nodes, CSS_MEDIA_AND, parent, result)
    if result <= 0 or result <= saved / sizeof(CssMediaNode): nodes.storage.len = saved
    return result

unsafe fn css_parse_range(p: ptr<char>, start: i64, length: i64, buffers: ptr<CssBuffers>, counts: ptr<CssParseCounts>, conditions: bool, supports: fnptr<(ptr<char>, i64, i64) -> i64>, layers: ptr<Buffer<CssLayer>>, media: i64, keyframes: ptr<Buffer<CssKeyframesRange>>, layer: i64, queries: ptr<Buffer<CssMediaNode>>) -> i64:
    let position: i64 = start
    let rule_count: i64 = counts.rule_count
    let selector_count: i64 = counts.selector_count
    let declaration_count: i64 = counts.declaration_count
    let end: i64 = length
    let groups: [8]CssGroup
    let depth: i64 = 0
    while position < end or depth > 0:
        css_skip_space(p, &position, end)
        if position >= end:
            if depth == 0: break
            position = end + 1
            depth -= 1
            let group: ptr<CssGroup> = &groups[depth]
            if group.media_offset >= 0 and rule_count == group.rules and buffer_len(layers) == group.layers and buffer_len(keyframes) == group.keyframes:
                queries.storage.len = group.media_offset
            end = groups[depth].end
            media = groups[depth].media
            layer = groups[depth].layer
            continue
        let comment: i64 = css_skip_comment(p, &position, end)
        if comment < 0:
            if depth == 0: return css_parse_tail(rule_count)
            position = end
            continue
        if comment > 0: continue
        if p[position] == '@':
            let prefix: i64 = position + 1
            let name: i64 = prefix
            while name < end and css_ident_byte(p[name]): name += 1
            let boundary: i64 = css_find_delimiter(p, &position, end, ';', '{')
            if boundary < 0:
                if depth == 0: return css_parse_tail(rule_count)
                position = end
                continue
            let block: bool = boundary < end and p[boundary] == '{'
            let close: i64 = boundary
            if block:
                position += 1
                close = css_find_delimiter(p, &position, end, '}', '}')
                if close < 0 or close == end:
                    if depth == 0: return css_parse_tail(rule_count)
                    position = end
                    continue
                if keyframes != (0 as ptr<Buffer<CssKeyframesRange>>) and css_range_equal(p as string, prefix, name - prefix, "keyframes"):
                    if buffer_len(keyframes) < CSS_KEYFRAMES_LIMIT:
                        let recorded: i64 = buffer_push(keyframes, CssKeyframesRange(name, boundary, close, media, layer))
                        if recorded < 0: return recorded
                    position = close + 1
                    continue
            if depth < 8 or not block:
                let query: i64 = media
                let enabled: bool = false
                let nested_layer: i64 = layer
                let media_offset: i64 = -1
                if css_range_equal(p as string, prefix, name - prefix, "layer"):
                    let id: i64 = css_layer_prelude(p, name, boundary, layer, block, media, layers)
                    if id < 0 and id != -22: return id
                    if id > 0 and block:
                        enabled = true
                        nested_layer = id
                elif conditions and block:
                    if css_range_equal(p as string, prefix, name - prefix, "media"):
                        media_offset = queries.storage.len
                        query = css_media_parse(p, name, boundary, queries, media)
                        if query <= CSS_MEDIA_INVALID: return query
                        enabled = query >= 0
                    elif css_range_equal(p as string, prefix, name - prefix, "supports"):
                        enabled = supports(p, name, boundary) > 0
                if enabled:
                    let frames: i64 = 0
                    if media_offset >= 0: frames = buffer_len(keyframes)
                    groups[depth] = CssGroup(end, media, layer, media_offset, rule_count, buffer_len(layers), frames)
                    depth += 1
                    end = close
                    media = query
                    layer = nested_layer
                    position = boundary + 1
                    continue
            position = min(end, close + 1)
            continue
        if p[position] == '}':
            position += 1
            continue
        let selector_start: i64 = position
        let opening: i64 = css_find_delimiter(p, &position, end, '{', '}')
        if opening < 0 or opening == end:
            if depth == 0: return css_parse_tail(rule_count)
            position = end
            continue
        if p[opening] == '}':
            position += 1
            continue
        let selector_begin: i64 = css_trim_start(p, selector_start, opening)
        let selector_end: i64 = css_trim_end(p, selector_begin, opening)
        position = opening + 1
        let rule_index: i64 = rule_count
        let selectors_before: i64 = selector_count
        let declarations_before: i64 = declaration_count
        let selector_buffers: CssSelectorBuffers = CssSelectorBuffers(buffers.selectors, &selector_count, buffers.selector_capacity)
        let split_status: i64 = css_selector_split(p, selector_begin, selector_end, rule_index, &selector_buffers)
        if split_status == -7: return -7
        if split_status < 0:
            selector_count = selectors_before
            let close: i64 = css_find_delimiter(p, &position, end, '}', '}')
            if close < 0 or close == end:
                if depth == 0: return css_parse_tail(rule_count)
                position = end
                continue
            position += 1
            continue
        if rule_count >= buffers.rule_capacity: return -7
        let complete: bool = false
        while true:
            css_skip_space(p, &position, end)
            let inner_comment: i64 = css_skip_comment(p, &position, end)
            if inner_comment < 0 or position >= end: break
            if inner_comment > 0: continue
            if p[position] == '}':
                position += 1
                complete = true
                break
            if p[position] == ';':
                position += 1
                continue
            let declaration: CssDeclaration
            let parsed: i64 = css_read_declaration(p, &position, end, &declaration)
            if parsed < 0: break
            if parsed != 0: continue
            if declaration_count >= buffers.declaration_capacity: return -7
            declaration.owner = rule_index
            buffers.declarations[declaration_count] = declaration
            declaration_count += 1
        if not complete:
            if depth == 0: return css_parse_tail(rule_count)
            selector_count = selectors_before
            declaration_count = declarations_before
            position = end
            continue
        buffers.rules[rule_index] = CssRule(selectors_before, selector_count - selectors_before, declarations_before, declaration_count - declarations_before, media, layer, 0)
        rule_count += 1
        counts.rule_count = rule_count
        counts.selector_count = selector_count
        counts.declaration_count = declaration_count
    return rule_count
