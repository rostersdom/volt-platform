use css_language_tables

const CSS_LANG_LIMIT: i64 = 255

struct CssLanguagePart:
    text: ptr<char>
    length: i64

fn css_lang_lower(c: char) -> char:
    if c >= 'A' and c <= 'Z': return (c as i64 + 32) as char
    return c

unsafe fn css_lang_lookup(table: CssLanguageTable, key: ptr<char>, length: i64) -> CssLanguagePart:
    if length <= table.key_width:
        let records: ptr<char> = table.records as ptr<char>
        let low: i64 = 0
        let high: i64 = table.count
        while low < high:
            let middle: i64 = (low + high) / 2
            let record: ptr<char> = records + middle * (table.key_width + table.value_width)
            let difference: i64 = 0
            for i in 0..table.key_width:
                let byte: char = ' '
                if i < length: byte = css_lang_lower(key[i])
                difference = byte as i64 - record[i] as i64
                if difference != 0: break
            if difference == 0:
                let value: ptr<char> = record + table.key_width
                let size: i64 = 0
                while size < table.value_width and value[size] != ' ': size += 1
                return CssLanguagePart(value, size)
            if difference > 0: low = middle + 1
            else: high = middle
    return CssLanguagePart(0 as ptr<char>, 0)

unsafe fn css_lang_subtag(text: ptr<char>, at: i64, length: i64) -> i64:
    while at < length and text[at] != '-': at += 1
    return at

unsafe fn css_lang_shape(text: ptr<char>, length: i64, ranges: bool) -> bool:
    if length > CSS_LANG_LIMIT or length < 0: return false
    if length == 0: return true
    let at: i64 = 0
    while at < length:
        let stop: i64 = css_lang_subtag(text, at, length)
        let size: i64 = stop - at
        if size < 1 or size > 8: return false
        if not (ranges and size == 1 and text[at] == '*'):
            for i in at..stop:
                let c: char = css_lang_lower(text[i])
                if c >= 'a' and c <= 'z': continue
                if at == 0 or c < '0' or c > '9': return false
        if stop == length: return true
        at = stop + 1
    return false

unsafe fn css_lang_append(out: ptr<char>, used: i64, value: CssLanguagePart) -> i64:
    if value.length > CSS_LANG_LIMIT - used: return -1
    for i in 0..value.length: out[used + i] = css_lang_lower(value.text[i])
    return used + value.length

unsafe fn css_lang_normalize(text: ptr<char>, length: i64, ranges: bool, out: ptr<char>) -> i64:
    if not css_lang_shape(text, length, ranges): return -1
    if length == 0: return 0
    let whole: CssLanguagePart = css_lang_lookup(css_lang_tag_table(), text, length)
    if whole.length > 0:
        text = whole.text
        length = whole.length
    let first: i64 = css_lang_subtag(text, 0, length)
    let primary: CssLanguagePart = css_lang_lookup(css_lang_primary_table(), text, first)
    if primary.length == 0: primary = CssLanguagePart(text, first)
    let prefix: CssLanguagePart = css_lang_lookup(css_lang_extlang_table(), primary.text, primary.length)
    let used: i64 = 0
    if prefix.length > 0:
        used = css_lang_append(out, used, prefix)
        out[used] = '-'
        used += 1
    used = css_lang_append(out, used, primary)
    let at: i64 = first + 1
    let extension: bool = first == 1 and css_lang_lower(text[0]) == 'x'
    # shortcut: preserve extension order until full BCP 47 extension canonicalization is available.
    while at < length:
        let stop: i64 = css_lang_subtag(text, at, length)
        let part: CssLanguagePart = CssLanguagePart(text + at, stop - at)
        if part.length == 1 and text[at] != '*': extension = true
        if not extension:
            let alias: CssLanguagePart
            if part.length == 2: alias = css_lang_lookup(css_lang_region_table(), part.text, part.length)
            elif part.length >= 4: alias = css_lang_lookup(css_lang_variant_table(), part.text, part.length)
            if alias.length > 0: part = alias
        if used < 0 or used >= CSS_LANG_LIMIT: return -1
        out[used] = '-'
        used = css_lang_append(out, used + 1, part)
        at = stop + 1
    return used

unsafe fn css_lang_part_equal(left: ptr<char>, left_size: i64, right: ptr<char>, right_size: i64) -> bool:
    if left_size != right_size: return false
    for i in 0..left_size:
        if left[i] != right[i]: return false
    return true

# RFC 4647 extended filtering. A singleton can be matched but may not be skipped.
unsafe fn css_lang_match(tag: ptr<char>, tag_length: i64, range: ptr<char>, range_length: i64) -> bool:
    if tag_length < 0 or range_length < 0: return false
    if tag_length == 0 or range_length == 0: return tag_length == range_length
    let a: i64 = css_lang_subtag(tag, 0, tag_length)
    let b: i64 = css_lang_subtag(range, 0, range_length)
    if not (b == 1 and range[0] == '*') and not css_lang_part_equal(tag, a, range, b): return false
    a += 1
    b += 1
    while b < range_length:
        let bend: i64 = css_lang_subtag(range, b, range_length)
        if bend == b + 1 and range[b] == '*':
            b = bend + 1
            continue
        if a >= tag_length: return false
        let aend: i64 = css_lang_subtag(tag, a, tag_length)
        if css_lang_part_equal(tag + a, aend - a, range + b, bend - b): b = bend + 1
        elif aend == a + 1: return false
        a = aend + 1
    return true
