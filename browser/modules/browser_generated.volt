use css

const WEB_BEFORE: i64 = 1
const WEB_AFTER: i64 = 2
const WEB_GENERATED_VALUE_LIMIT: i64 = 4096
const WEB_GENERATED_TEXT_LIMIT: i64 = 262144
const WEB_GENERATED_BOX_LIMIT: i64 = 8192

# The pseudo-element must end the selector and belong to its final compound.
# A zero-length prefix means the implicit universal selector.
unsafe fn web_generated_selector(p: ptr<char>, start: i64, end: ptr<i64>) -> i64:
    let at: i64 = start
    while at < end[0]:
        let comment: i64 = css_skip_comment(p, &at, end[0])
        if comment < 0: return -1
        if comment > 0: continue
        if p[at] == '[' or p[at] == '(':
            let close: char = ']'
            if p[at] == '(': close = ')'
            at += 1
            if css_find_delimiter(p, &at, end[0], close, close) < 0 or at == end[0]: return -1
        elif p[at] == ':':
            let first: i64 = at
            at += 1
            let double: bool = at < end[0] and p[at] == ':'
            if double: at += 1
            let name: i64 = at
            while at < end[0] and css_ident_byte(p[at]): at += 1
            let kind: i64 = 0
            if css_range_equal(p as string, name, at - name, "before"): kind = WEB_BEFORE
            elif css_range_equal(p as string, name, at - name, "after"): kind = WEB_AFTER
            if kind != 0:
                if css_trivia(p, at, end[0]) != end[0]: return -1
                if first > start and (css_space(p[first - 1]) or css_combinator(p[first - 1])): return -1
                end[0] = first
                return kind
            if double or name == at: return -1
            continue
        at += 1
    return 0

# Parses a list of CSS strings and attr(<ident>). With no output this only validates syntax.
# -1 suppresses generation; -2 is an unsupported or out-of-bounds value.
unsafe fn web_generated_content(p: ptr<char>, start: i64, end: i64, html: string, html_size: i64, node: ptr<HtmlNode>, attrs: ptr<HtmlAttribute>, out: ptr<char>, capacity: i64) -> i64:
    if start >= end or end - start > WEB_GENERATED_VALUE_LIMIT: return -2
    if css_range_equal(p as string, start, end - start, "none") or css_range_equal(p as string, start, end - start, "normal"): return -1
    let at: i64 = start
    let used: i64 = 0
    while at < end:
        let quote: char = p[at]
        if quote == '\'' or quote == '"':
            at += 1
            while at < end and p[at] != quote:
                let c: char = p[at]
                if c == '\r' or c == '\n' or c == 12 as char: return -2
                at += 1
                if c == '\\':
                    if at == end: return -2
                    c = p[at]
                    let digit: i64 = css_hex_digit(c)
                    if digit >= 0:
                        let scalar: i64 = 0
                        for i in 0..6:
                            scalar = scalar * 16 + digit
                            at += 1
                            if at == end: break
                            digit = css_hex_digit(p[at])
                            if digit < 0: break
                        if at < end and (css_space(p[at]) or p[at] == 12 as char):
                            if p[at] == '\r' and at + 1 < end and p[at + 1] == '\n': at += 1
                            at += 1
                        if out != (0 as ptr<char>):
                            if scalar == 0 or not utf8_is_scalar(scalar): scalar = 0xfffd
                            let n: i64 = utf8_write(scalar, out + used, capacity - used)
                            if n < 0: return -2
                            used += n
                        continue
                    at += 1
                    if c == '\r' and at < end and p[at] == '\n': at += 1
                    if c == '\r' or c == '\n' or c == 12 as char: continue
                if out != (0 as ptr<char>):
                    if used == capacity: return -2
                    out[used] = c
                    used += 1
            if at == end: return -2
            at += 1
        elif end - at >= 6 and css_range_equal(p as string, at, 5, "attr("):
            let name: i64 = css_trivia(p, at + 5, end)
            if name < 0 or not css_ident_start(p, name, end): return -2
            let stop: i64 = name
            while stop < end and css_ident_byte(p[stop]): stop += 1
            let size: i64 = stop - name
            if size > 256: return -2
            at = css_trivia(p, stop, end)
            if at < 0 or at == end or p[at] != ')': return -2
            at += 1
            if out != (0 as ptr<char>):
                let key: [257]char
                for i in 0..size: key[i] = p[name + i]
                key[size] = '\0'
                let index: i64 = css_find_html_attribute(html, node, attrs, (&key[0]) as string)
                if index >= 0 and attrs[index].has_value:
                    let attr: ptr<HtmlAttribute> = &attrs[index]
                    let n: i64 = html_decode_range(html as ptr<char>, html_size, attr.value_start, attr.value_length, out + used, capacity + 1 - used)
                    if n < 0: return -2
                    used += n
        else: return -2
        at = css_trivia(p, at, end)
        if at < 0: return -2
    return used
