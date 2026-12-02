use browser_css_cascade

const WEB_VAR_BYTES: i64 = 2097152
const WEB_VAR_VALUE: i64 = 4096
const WEB_VAR_COUNT: i64 = 8192
const WEB_VAR_DEPTH: i64 = 32
const WEB_VAR_WORK: i64 = 16777216
const WEB_VAR_PENDING: i64 = 3

struct WebVar:
    name: i64
    length: i64
    bucket: i64
    previous: i64
    inherited: i64
    end: i64
    rank: i64
    raw: ptr<char>
    raw_length: i64
    state: i64
    value: i64
    size: i64
    visit: i64
    low: i64
    stack_link: i64
    candidates: i64
    rollback: WebRollback

struct WebVarCandidate:
    rank: i64
    raw: ptr<char>
    length: i64
    next: i64

struct WebVars:
    entries: Buffer<WebVar>
    candidates: Buffer<WebVarCandidate>
    bytes: ByteBuffer
    heads: [512]i64
    first: i64
    end: i64
    work: i64
    page_work: i64
    serial: i64
    stack: i64

struct WebVarCall:
    name: i64
    length: i64
    fallback: i64
    close: i64

unsafe fn web_var_name(p: ptr<char>, length: i64) -> bool:
    if length < 3 or length > 256 or p[0] != '-' or p[1] != '-': return false
    for i in 2..length:
        if not css_ident_byte(p[i]): return false
    return true

unsafe fn web_var_next(p: ptr<char>, at: i64, end: i64) -> i64:
    while at < end:
        let c: char = p[at]
        if c == '"' or c == '\'':
            at += 1
            while at < end and p[at] != c:
                if p[at] == '\\': at += 1
                at += 1
            at += 1
        elif c == '/' and at + 1 < end and p[at + 1] == '*':
            if css_skip_comment(p, &at, end) < 0: return -1
        elif c == '#' or c == '@':
            at += 1
            while at < end and css_ident_byte(p[at]): at += 1
        elif css_ident_byte(c):
            let start: i64 = at
            while at < end and css_ident_byte(p[at]): at += 1
            if at < end and p[at] == '(':
                if css_range_equal(p as string, start, at - start, "var"): return start
                if css_range_equal(p as string, start, at - start, "url"):
                    at += 1
                    if css_find_delimiter(p, &at, end, ')', ')') < 0: return -1
                    at += 1
        elif c == '\\': at += 2
        else: at += 1
    return -1

unsafe fn web_var_call(p: ptr<char>, start: i64, end: i64, call: ptr<WebVarCall>) -> bool:
    let close: i64 = start + 4
    if css_find_delimiter(p, &close, end, ')', ')') < 0 or close == end: return false
    let name: i64 = css_trivia(p, start + 4, close)
    if name < 0: return false
    let last: i64 = name
    while last < close and css_ident_byte(p[last]): last += 1
    let size: i64 = last - name
    if not web_var_name(p + name, size): return false
    let comma: i64 = css_trivia(p, last, close)
    if comma < 0 or (comma < close and p[comma] != ','): return false
    let fallback: i64 = -1
    if comma < close: fallback = comma + 1
    call[0] = WebVarCall(name, size, fallback, close)
    return true

unsafe fn web_var_syntax(p: ptr<char>, at: i64, end: i64) -> bool:
    for step in 0..128:
        let ref: i64 = web_var_next(p, at, end)
        if ref < 0: return true
        let call: WebVarCall
        if not web_var_call(p, ref, end, &call): return false
        at = ref + 4
    return false

unsafe fn web_var_declaration_valid(p: ptr<char>, start: i64, end: i64) -> bool:
    let at: i64 = start
    if css_find_delimiter(p, &at, end, '!', ']') != end: return false
    at = start
    if css_find_delimiter(p, &at, end, ')', '}') != end: return false
    if web_var_next(p, start, end) < 0: return true
    return web_var_syntax(p, start, end)

unsafe fn web_var_bucket(p: ptr<char>, length: i64) -> i64:
    let hash: i64 = 0
    for i in 0..length: hash = (hash * 31 + p[i] as i64) & 511
    return hash

# Indices in the hash chains are one-based so a zeroed table is empty.
unsafe fn web_var_find(vars: ptr<WebVars>, p: ptr<char>, length: i64, bucket: i64) -> i64:
    let entries: ptr<WebVar> = buffer_data(&vars.entries)
    let bytes: ptr<char> = vars.bytes.data as ptr<char>
    let id: i64 = vars.heads[bucket]
    for step in 0..128:
        if id == 0: return 0
        let entry: ptr<WebVar> = &entries[id - 1]
        if entry.length == length and css_bytes_equal(bytes + entry.name, p, length, false): return id
        id = entry.previous
    return -1

unsafe fn web_var_pop(vars: ptr<WebVars>, count: i64):
    let entries: ptr<WebVar> = buffer_data(&vars.entries)
    let at: i64 = buffer_len(&vars.entries)
    while at > count:
        at -= 1
        vars.heads[entries[at].bucket] = entries[at].previous
        vars.bytes.len = entries[at].name
    vars.entries.storage.len = count * sizeof(WebVar)

unsafe fn web_var_begin(vars: ptr<WebVars>, node: i64):
    let entries: ptr<WebVar> = buffer_data(&vars.entries)
    let count: i64 = buffer_len(&vars.entries)
    while count > 0 and entries[count - 1].end <= node: count -= 1
    web_var_pop(vars, count)
    vars.first = count
    vars.end = -1
    vars.work = 262144
    vars.candidates.storage.len = 0

unsafe fn web_var_append(vars: ptr<WebVars>, p: ptr<char>, length: i64) -> i64:
    let start: i64 = vars.bytes.len
    if length > WEB_VAR_BYTES - start or bytes_reserve(&vars.bytes, start + length) < 0: return -1
    for i in 0..length: vars.bytes.data[start + i] = p[i] as u8
    vars.bytes.len += length
    return start

unsafe fn web_var_record(vars: ptr<WebVars>, entry: ptr<WebVar>, rank: i64, raw: ptr<char>, length: i64) -> i64:
    let status: i64 = buffer_push(&vars.candidates, WebVarCandidate(rank, raw, length, entry.candidates))
    if status < 0: return status
    entry.candidates = buffer_len(&vars.candidates)
    return 0

unsafe fn web_var_declare(vars: ptr<WebVars>, layout: ptr<CssLayoutContext>, node: i64, source: string, decl: ptr<CssDeclaration>, rank: i64, record: bool) -> i64:
    let p: ptr<char> = source as ptr<char>
    let name: ptr<char> = p + decl.property_start
    let length: i64 = decl.property_length
    if not web_var_charge(vars, length): return 0
    let raw: ptr<char> = p + decl.value_start
    let bucket: i64 = web_var_bucket(name, length)
    let old: i64 = web_var_find(vars, name, length, bucket)
    if old < 0: return 0
    if old > vars.first:
        let entry: ptr<WebVar> = buffer_data(&vars.entries) + old - 1
        if rank >= entry.rank:
            entry.rank = rank
            entry.raw = raw
            entry.raw_length = decl.value_length
        if record: return web_var_record(vars, entry, rank, raw, decl.value_length)
        return 0
    let count: i64 = buffer_len(&vars.entries)
    if count >= WEB_VAR_COUNT or buffer_reserve(&vars.entries, count + 1) < 0: return 0
    if vars.end < 0:
        let ancestor: i64 = node
        while ancestor > 0 and layout.nodes[ancestor].next_sibling < 0: ancestor = layout.nodes[ancestor].parent
        vars.end = layout.node_count
        if ancestor > 0: vars.end = layout.nodes[ancestor].next_sibling
    let start: i64 = web_var_append(vars, name, length)
    if start < 0: return 0
    let entries: ptr<WebVar> = buffer_data(&vars.entries)
    entries[count] = WebVar(start, length, bucket, vars.heads[bucket], old, vars.end, rank, raw, decl.value_length, 0, 0, 0, 0, 0, 0, 0, WebRollback(0, false, false))
    vars.heads[bucket] = count + 1
    vars.entries.storage.len += sizeof(WebVar)
    if record: return web_var_record(vars, &entries[count], rank, raw, decl.value_length)
    return 0

unsafe fn web_var_copy(out: ptr<char>, used: ptr<i64>, p: ptr<char>, length: i64) -> bool:
    if length > WEB_VAR_VALUE - used[0]: return false
    for i in 0..length: out[used[0] + i] = p[i]
    used[0] += length
    return true

unsafe fn web_var_literal(out: ptr<char>, used: ptr<i64>, p: ptr<char>, start: i64, end: i64) -> bool:
    let at: i64 = start
    let quote: char = '\0'
    while at < end:
        let c: char = p[at]
        if c == '\\': at += 1
        elif quote != '\0':
            if c == quote: quote = '\0'
        elif c == '"' or c == '\'': quote = c
        elif c == '/' and at + 1 < end and p[at + 1] == '*':
            if not web_var_copy(out, used, p + start, at - start): return false
            if css_skip_comment(p, &at, end) < 0: return false
            if not web_var_copy(out, used, " " as ptr<char>, 1): return false
            start = at
            continue
        at += 1
    return web_var_copy(out, used, p + start, end - start)

unsafe fn web_var_charge(vars: ptr<WebVars>, length: i64) -> bool:
    if length > vars.work or length > vars.page_work: return false
    vars.work -= length
    vars.page_work -= length
    return true

unsafe fn web_var_expand(vars: ptr<WebVars>, p: ptr<char>, start: i64, end: i64, out: ptr<char>, used: ptr<i64>, depth: i64) -> bool:
    if depth >= WEB_VAR_DEPTH or not web_var_charge(vars, end - start): return false
    let at: i64 = start
    let entries: ptr<WebVar> = buffer_data(&vars.entries)
    while at < end:
        let ref: i64 = web_var_next(p, at, end)
        if ref < 0: return web_var_literal(out, used, p, at, end)
        if not web_var_literal(out, used, p, at, ref): return false
        let call: WebVarCall
        if not web_var_call(p, ref, end, &call): return false
        let name: ptr<char> = p + call.name
        let id: i64 = web_var_find(vars, name, call.length, web_var_bucket(name, call.length))
        # Keep substituted tokens separate from their neighbors (e.g. var(--n)px).
        if not web_var_copy(out, used, " " as ptr<char>, 1): return false
        if id > 0 and entries[id - 1].state == 2:
            let entry: ptr<WebVar> = &entries[id - 1]
            if not web_var_charge(vars, entry.size): return false
            if not web_var_copy(out, used, (vars.bytes.data as ptr<char>) + entry.value, entry.size): return false
        else:
            if call.fallback < 0 or not web_var_expand(vars, p, call.fallback, call.close, out, used, depth + 1): return false
        if not web_var_copy(out, used, " " as ptr<char>, 1): return false
        at = call.close + 1
    return true

unsafe fn web_var_keyword(p: ptr<char>, end: i64) -> i64:
    let start: i64 = css_trivia(p, 0, end)
    if start < 0: return 0
    let at: i64 = start
    while at < end and css_ident_byte(p[at]): at += 1
    if css_trivia(p, at, end) != end: return 0
    let source: string = p as string
    if css_range_equal(source, start, at - start, "initial"): return WEB_VALUE_INITIAL
    if css_range_equal(source, start, at - start, "inherit") or css_range_equal(source, start, at - start, "unset"): return WEB_VALUE_INHERIT
    if css_range_equal(source, start, at - start, "revert"): return WEB_VALUE_REVERT
    if css_range_equal(source, start, at - start, "revert-layer"): return WEB_VALUE_REVERT_LAYER
    return 0

unsafe fn web_var_revert(vars: ptr<WebVars>, entry: ptr<WebVar>, keyword: i64):
    let history: ptr<WebVarCandidate> = buffer_data(&vars.candidates)
    while keyword == WEB_VALUE_REVERT or keyword == WEB_VALUE_REVERT_LAYER:
        let best: i64 = 0
        if web_rollback_cutoff(&entry.rollback, entry.rank, keyword):
            let at: i64 = entry.candidates
            while at > 0 and web_var_charge(vars, 1):
                let candidate: ptr<WebVarCandidate> = &history[at - 1]
                if candidate.rank < entry.rank and (best == 0 or candidate.rank > history[best - 1].rank) and web_rollback_allows(&entry.rollback, candidate.rank): best = at
                at = candidate.next
            if at > 0: best = 0
        if best == 0:
            entry.rank = 0
            entry.raw = "unset" as ptr<char>
            entry.raw_length = 5
            return
        let prior: ptr<WebVarCandidate> = &history[best - 1]
        entry.rank = prior.rank
        entry.raw = prior.raw
        entry.raw_length = prior.length
        keyword = web_var_keyword(entry.raw, entry.raw_length)

unsafe fn web_var_default(entry: ptr<WebVar>, entries: ptr<WebVar>, keyword: i64):
    entry.state = -1
    if keyword == WEB_VALUE_INHERIT and entry.inherited > 0:
        let parent: ptr<WebVar> = &entries[entry.inherited - 1]
        entry.state = parent.state
        entry.value = parent.value
        entry.size = parent.size

# Mark every member of each dependency cycle before expanding any fallback.
unsafe fn web_var_cycles(vars: ptr<WebVars>, id: i64, depth: i64) -> bool:
    if depth >= WEB_VAR_DEPTH: return false
    let entries: ptr<WebVar> = buffer_data(&vars.entries)
    let entry: ptr<WebVar> = &entries[id - 1]
    vars.serial += 1
    entry.visit = vars.serial
    entry.low = entry.visit
    entry.stack_link = vars.stack
    entry.state = 1
    vars.stack = id
    let self_cycle: bool = false
    let valid: bool = entry.raw_length <= WEB_VAR_VALUE
    if valid:
        if not web_var_charge(vars, entry.raw_length): return false
        let at: i64 = 0
        while at < entry.raw_length:
            let ref: i64 = web_var_next(entry.raw, at, entry.raw_length)
            if ref < 0: break
            let call: WebVarCall
            if not web_var_call(entry.raw, ref, entry.raw_length, &call):
                valid = false
                break
            let name: ptr<char> = entry.raw + call.name
            let dependency: i64 = web_var_find(vars, name, call.length, web_var_bucket(name, call.length))
            if dependency > vars.first:
                let neighbor: ptr<WebVar> = &entries[dependency - 1]
                if dependency == id: self_cycle = true
                if neighbor.visit == 0 and neighbor.state == 0:
                    if not web_var_cycles(vars, dependency, depth + 1): return false
                    entry.low = min(entry.low, neighbor.low)
                elif neighbor.state == 1: entry.low = min(entry.low, neighbor.visit)
            at = ref + 4
    if entry.low == entry.visit:
        let cyclic: bool = self_cycle or vars.stack != id
        while true:
            let member: i64 = vars.stack
            let item: ptr<WebVar> = &entries[member - 1]
            vars.stack = item.stack_link
            item.state = 0
            if cyclic or (member == id and not valid): item.state = -1
            if member == id: break
    return true

unsafe fn web_var_resolve(vars: ptr<WebVars>, id: i64, depth: i64):
    let entries: ptr<WebVar> = buffer_data(&vars.entries)
    let entry: ptr<WebVar> = &entries[id - 1]
    if entry.state != 0: return
    if depth >= WEB_VAR_DEPTH or entry.raw_length > WEB_VAR_VALUE or not web_var_charge(vars, entry.raw_length):
        entry.state = -1
        return
    let keyword: i64 = web_var_keyword(entry.raw, entry.raw_length)
    if keyword != 0:
        web_var_default(entry, entries, keyword)
        return
    entry.state = 1
    let at: i64 = 0
    # Reference edges in fallbacks participate in cycles even if the fallback is unused.
    while at < entry.raw_length:
        let ref: i64 = web_var_next(entry.raw, at, entry.raw_length)
        if ref < 0: break
        let call: WebVarCall
        if not web_var_call(entry.raw, ref, entry.raw_length, &call):
            entry.state = -1
            return
        let name: ptr<char> = entry.raw + call.name
        let dependency: i64 = web_var_find(vars, name, call.length, web_var_bucket(name, call.length))
        if dependency > 0:
            web_var_resolve(vars, dependency, depth + 1)
            if entries[dependency - 1].state == WEB_VAR_PENDING:
                entry.state = WEB_VAR_PENDING
                return
        at = ref + 4
    entry.state = -1
    let value: [4097]char
    let used: i64 = 0
    if not web_var_expand(vars, entry.raw, 0, entry.raw_length, &value[0], &used, 0): return
    let expanded: i64 = web_var_keyword(&value[0], used)
    if expanded == WEB_VALUE_REVERT or expanded == WEB_VALUE_REVERT_LAYER:
        web_var_revert(vars, entry, expanded)
        entry.state = WEB_VAR_PENDING
        return
    if expanded != 0:
        web_var_default(entry, entries, expanded)
        return
    let first: i64 = css_trim_start(&value[0], 0, used)
    let length: i64 = css_trim_end(&value[0], first, used) - first
    let stored: i64 = web_var_append(vars, &value[first], length)
    if stored < 0: return
    entry.state = 2
    entry.value = stored
    entry.size = length

unsafe fn web_var_finish(vars: ptr<WebVars>):
    let count: i64 = buffer_len(&vars.entries)
    let entries: ptr<WebVar> = buffer_data(&vars.entries)
    if count == vars.first: return
    for id in vars.first..count:
        let entry: ptr<WebVar> = &entries[id]
        if entry.candidates > 0: web_var_revert(vars, entry, web_var_keyword(entry.raw, entry.raw_length))
    while web_var_charge(vars, count - vars.first):
        vars.serial = 0
        vars.stack = 0
        for id in vars.first..count:
            let entry: ptr<WebVar> = &entries[id]
            if entry.state == WEB_VAR_PENDING:
                entry.state = 0
                entry.visit = 0
        for id in vars.first..count:
            if entries[id].state == 0 and entries[id].visit == 0 and not web_var_cycles(vars, id + 1, 0):
                # Discard only the unfinished dependency component, not independent properties.
                while vars.stack > 0:
                    let member: ptr<WebVar> = &entries[vars.stack - 1]
                    member.state = -1
                    vars.stack = member.stack_link
        for id in vars.first..count: web_var_resolve(vars, id + 1, 0)
        let retry: bool = false
        for id in vars.first..count:
            if entries[id].state == WEB_VAR_PENDING:
                retry = true
                break
        if not retry: return
        # Revisit changed expressions and their dependents, not already settled values.
    for id in vars.first..count:
        if entries[id].state != 2: entries[id].state = -1
