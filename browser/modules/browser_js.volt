# The helper runs on a private socket; all document data and edits are length-delimited.
use css
use process
use http
use fs
use browser_identity
use browser_styles

const BROWSER_JS_INIT_MS: i64 = 750
const BROWSER_JS_CLICK_MS: i64 = 100
const BROWSER_JS_SCRIPT_LIMIT: i64 = 16
const BROWSER_JS_CODE_BYTES: i64 = 65536
const BROWSER_JS_REPLY_LIMIT: i64 = 16 + CSS_TEXT_OVERRIDE_LIMIT * (16 + CSS_OVERRIDE_BYTES)
const BROWSER_JS_CSS_BYTES: i64 = 4096
const BROWSER_JS_CSS_QUERIES: i64 = 256
const BROWSER_JS_POLICY: i64 = 3
const BROWSER_JS_WORKERS: i64 = 8
const JS_SLOT_FREE: i32 = 0
const JS_SLOT_LIVE: i32 = 1
const JS_SLOT_RETIRED: i32 = 2
const JS_SLOT_REAPING: i32 = 3

struct BrowserJsChild:
    state: i32
    pidfd: i32
    pid: i64
    signalled: bool

struct BrowserWorker:
    pid: i64
    child: ptr<BrowserJsChild>
    fd: i64

struct BrowserJs:
    pid: i64
    child: ptr<BrowserJsChild>
    fd: i64
    target_count: i64
    targets: [64]i64
    text: ptr<CssTextOverrides>
    notice: i64
    viewport_width: i64
    viewport_height: i64
    completed_scripts: i64
    style_context: ptr<char>
    style_read: fnptr<(ptr<char>, i64, i64) -> i64>

struct BrowserJsDocument:
    source: string
    nodes: ptr<HtmlNode>
    attributes: ptr<HtmlAttribute>
    node_count: i64

struct BrowserJsReply:
    text: ptr<CssTextOverrides>
    script_error: bool
    prevent_default: bool

struct BrowserJsClick:
    pid: i64
    deadline: i64
    request: [129]i64
    sent: i64
    received: i64
    length: i64
    frame: ByteBuffer
    probes: i64
    probe_reply: i64
    probe_sent: i64
    probe_ready: bool

struct BrowserJsScripts:
    frames: ByteBuffer
    count: i64
    source_bytes: i64

unsafe native fn __volt_js_readlink(path: ptr<char>, output: ptr<char>, capacity: i64) -> i64:
{
    mov eax, 89
    syscall
}

unsafe native fn __volt_js_socketpair(pair: ptr<i32>) -> i64:
{
    mov r10, rdi
    mov edi, 1                 # AF_UNIX
    mov esi, 0x80001           # SOCK_STREAM | SOCK_CLOEXEC
    xor edx, edx
    mov eax, 53
    syscall
}

unsafe native fn __volt_js_nonblock(fd: i64) -> i64:
{
    mov esi, 4                 # F_SETFL
    mov edx, 0x800             # O_NONBLOCK
    mov eax, 72
    syscall
}

unsafe native fn __volt_js_open_path(dir: i64, path: ptr<char>, flags: i64) -> i64:
{
    xor r10d, r10d
    mov eax, 257               # openat
    syscall
}

unsafe native fn __volt_js_dup(fd: i64) -> i64:
{
    mov esi, 1030              # F_DUPFD_CLOEXEC
    mov edx, 3
    mov eax, 72
    syscall
}

unsafe native fn __volt_js_euid() -> i64:
{
    mov eax, 107
    syscall
}

# Only raw syscalls between clone and exec, even when the parent has SDL threads.
unsafe native fn __volt_js_child_stdio(fd: i64, helper: i64, input: i64) -> i64:
{
    mov r8, rsi
    mov r9, rdx
    test rdi, rdi
    jz .Lvolt_js_clear_cloexec
    xor esi, esi
    xor edx, edx
    mov eax, 292               # dup3(fd, 0, 0)
    syscall
    jmp .Lvolt_js_close_deferred
.Lvolt_js_clear_cloexec:
    mov esi, 2                 # fcntl(0, F_SETFD, 0)
    xor edx, edx
    mov eax, 72
    syscall
.Lvolt_js_close_deferred:
    test rax, rax
    js .Lvolt_js_stdio_done
    mov edi, 1
    test r9, r9
    js .Lvolt_worker_close_fds
    mov rdi, r9
    mov esi, 1
    xor edx, edx
    mov eax, 292               # dup3(input, 1, 0) for the media worker
    syscall
    test rax, rax
    js .Lvolt_js_stdio_done
    mov edi, 2
.Lvolt_worker_close_fds:
    lea rsi, [r8-1]
    cmp rsi, rdi
    jb .Lvolt_worker_close_high
    xor edx, edx
    mov eax, 436               # close_range, Linux >= 5.9
    syscall
    test rax, rax
    js .Lvolt_js_stdio_done
.Lvolt_worker_close_high:
    lea rdi, [r8+1]
    mov esi, -1
    xor edx, edx
    mov eax, 436
    syscall
    test rax, rax
    js .Lvolt_js_stdio_done
    mov edi, 38                # PR_SET_NO_NEW_PRIVS before exec
    mov esi, 1
    xor r8d, r8d
    xor r10d, r10d
    mov eax, 157
    syscall
.Lvolt_js_stdio_done:
}

unsafe native fn __volt_js_exec(fd: i64, path: ptr<char>, args: ptr<ptr<char>>, env: ptr<ptr<char>>) -> i64:
{
    mov r10, rcx
    mov r8d, 0x1000            # AT_EMPTY_PATH: execute the verified open file.
    mov eax, 322               # execveat
    syscall
}

unsafe native fn __volt_js_fork(pidfd: ptr<i32>) -> i64:
{
    mov rdx, rdi
    mov edi, 0x1011            # clone(CLONE_PIDFD | SIGCHLD, NULL, pidfd, NULL, 0)
    xor esi, esi
    xor r10d, r10d
    xor r8d, r8d
    mov eax, 56
    syscall
}

unsafe native fn __volt_js_kill(pidfd: i64) -> i64:
{
    mov esi, 9
    xor edx, edx
    xor r10d, r10d
    mov eax, 424               # pidfd_send_signal; never signal a reused PID.
    syscall
}

unsafe native fn __volt_js_workers() -> ptr<BrowserJsChild>:
{
    .lcomm VOLT_js_workers, 256
    lea rax, [rip + VOLT_js_workers]
}

unsafe native fn __volt_js_transition(state: ptr<i32>, prior: i32, next: i32) -> bool:
{
    mov eax, esi
    lock cmpxchg dword ptr [rdi], edx
    sete al
    movzx eax, al
}

unsafe fn browser_js_reap():
    # Reap retired workers without blocking paint, navigation, or input.
    let slots: ptr<BrowserJsChild> = __volt_js_workers()
    let i: i64 = 0
    while i < BROWSER_JS_WORKERS:
        let child: ptr<BrowserJsChild> = &slots[i]
        i += 1
        if http_load_state(&child.state) != JS_SLOT_RETIRED or not __volt_js_transition(&child.state, JS_SLOT_RETIRED, JS_SLOT_REAPING): continue
        if not child.signalled:
            let sent: i64 = __volt_js_kill(child.pidfd as i64)
            child.signalled = sent == 0 or sent == -3
        let status: i32 = 0
        let waited: i64 = __volt_process_wait4(child.pid, &status, 1, 0 as ptr<char>)  # WNOHANG
        if waited == child.pid or waited == -10:
            close(child.pidfd as i64)
            __volt_js_transition(&child.state, JS_SLOT_REAPING, JS_SLOT_FREE)
        else:
            __volt_js_transition(&child.state, JS_SLOT_REAPING, JS_SLOT_RETIRED)

unsafe fn browser_js_claim() -> ptr<BrowserJsChild>:
    if sizeof(BrowserJsChild) * BROWSER_JS_WORKERS > 256: panic("JS worker registry size")
    browser_js_reap()
    let slots: ptr<BrowserJsChild> = __volt_js_workers()
    let i: i64 = 0
    while i < BROWSER_JS_WORKERS:
        let child: ptr<BrowserJsChild> = &slots[i]
        if __volt_js_transition(&child.state, JS_SLOT_FREE, JS_SLOT_LIVE):
            child.signalled = false
            return child
        i += 1
    return 0 as ptr<BrowserJsChild>

unsafe fn browser_js_text_free(text: ptr<CssTextOverrides>):
    if text != (0 as ptr<CssTextOverrides>): munmap(text as ptr<char>, sizeof(CssTextOverrides))

unsafe fn browser_js_stop(js: ptr<BrowserJs>):
    let worker: BrowserWorker = BrowserWorker(js.pid, js.child, js.fd)
    browser_worker_stop(&worker)
    js.pid = worker.pid
    js.child = worker.child

unsafe fn browser_worker_stop(worker: ptr<BrowserWorker>):
    if worker.pid <= 0: return
    close(worker.fd)
    __volt_js_transition(&worker.child.state, JS_SLOT_LIVE, JS_SLOT_RETIRED)
    worker.pid = 0
    worker.child = 0 as ptr<BrowserJsChild>
    browser_js_reap()

unsafe fn browser_js_close(js: ptr<BrowserJs>):
    browser_js_stop(js)
    browser_js_text_free(js.text)
    js.text = 0 as ptr<CssTextOverrides>
    js.notice = 0
    js.completed_scripts = 0

unsafe fn browser_js_trusted(fd: i64, kind: i64) -> bool:
    let metadata: [32]u64
    if __volt_fs_statx(fd, "" as ptr<char>, 0x1000, 11, &metadata[0]) < 0 or (metadata[0] & 11) != 11: return false
    let owner: i64 = (metadata[2] >> 32) as i64
    let mode: i64 = (metadata[3] >> 32 & 0xffff) as i64
    return (owner == 0 or owner == __volt_js_euid()) and (mode & 0xf000) == kind and (mode & 0x12) == 0

unsafe fn browser_worker_helper(name: string) -> i64:
    let path: [4096]char
    let size: i64 = __volt_js_readlink("/proc/self/exe" as ptr<char>, &path[0], 4096)
    if size < 1 or size == 4096: return -2
    let at: i64 = size
    while at > 0 and path[at - 1] != '/': at -= 1
    if at < 1: return -2
    path[at] = '\0'
    let dir: i64 = __volt_js_open_path(AT_FDCWD, &path[0], 0x290000)  # O_PATH | O_DIRECTORY | O_CLOEXEC
    if dir < 0: return dir
    defer close(dir)
    if not browser_js_trusted(dir, 0x4000): return -13
    let file: i64 = __volt_js_open_path(dir, name as ptr<char>, 0x2a0000)  # O_PATH | O_NOFOLLOW | O_CLOEXEC
    if file < 0: return file
    defer close(file)
    if not browser_js_trusted(file, 0x8000): return -13
    return __volt_js_dup(file)

unsafe fn browser_js_spawn(js: ptr<BrowserJs>) -> i64:
    let worker: BrowserWorker
    let agent: string = browser_user_agent()
    let computed: bool = js.style_context != (0 as ptr<char>)
    let status: i64 = browser_worker_spawn_extra("volt-js-modern", -1, agent, "--css-supports-v1", computed, &worker)
    if status == -2: status = browser_worker_spawn_extra("volt-js", -1, agent, "--css-supports-v1", computed, &worker)
    if status < 0: return status
    js.pid = worker.pid
    js.child = worker.child
    js.fd = worker.fd
    return 0

unsafe fn browser_worker_spawn(name: string, input: i64, argument: string, worker: ptr<BrowserWorker>) -> i64:
    return browser_worker_spawn_extra(name, input, argument, "", false, worker)

unsafe fn browser_worker_spawn_extra(name: string, input: i64, argument: string, extra: string, computed: bool, worker: ptr<BrowserWorker>) -> i64:
    let helper: i64 = browser_worker_helper(name)
    if helper < 0: return helper
    defer close(helper)
    let media: i64 = -1
    if input >= 0:
        media = __volt_js_dup(input)
        if media < 0: return media
    defer browser_worker_close_input(media)
    let args: [4]ptr<char>
    args[0] = name as ptr<char>
    if argument != "": args[1] = argument as ptr<char>
    if extra != "": args[2] = extra as ptr<char>
    let env: [3]ptr<char>
    # Old workers still get their original flag; only new workers use this capability.
    if extra == "--css-supports-v1": env[0] = "VOLT_JS_MEDIA_QUERIES=1" as ptr<char>
    if computed: env[1] = "VOLT_JS_COMPUTED_STYLE=1" as ptr<char>
    let pair: [2]i32
    let status: i64 = __volt_js_socketpair(&pair[0])
    if status < 0: return status
    status = __volt_js_nonblock(pair[0] as i64)
    if status < 0:
        close(pair[0] as i64)
        close(pair[1] as i64)
        return status
    let child: ptr<BrowserJsChild> = browser_js_claim()
    if child == (0 as ptr<BrowserJsChild>):
        close(pair[0] as i64)
        close(pair[1] as i64)
        return -16
    let pid: i64 = __volt_js_fork(&child.pidfd)
    if pid == 0:
        if __volt_js_child_stdio(pair[1] as i64, helper, media) == 0: __volt_js_exec(helper, "" as ptr<char>, &args[0], &env[0])
        __volt_process_exit(127)
    close(pair[1] as i64)
    if pid < 0:
        close(pair[0] as i64)
        __volt_js_transition(&child.state, JS_SLOT_LIVE, JS_SLOT_FREE)
        return pid
    child.pid = pid
    worker.pid = pid
    worker.child = child
    worker.fd = pair[0] as i64
    return 0

unsafe fn browser_worker_close_input(fd: i64):
    if fd >= 0: close(fd)

unsafe fn browser_js_send(js: ptr<BrowserJs>, bytes: ptr<char>, length: i64, time: ptr<HttpTransfer>) -> bool:
    return http_write_all(js.fd, bytes as ptr<u8>, length, time) == length

unsafe fn browser_js_read(js: ptr<BrowserJs>, bytes: ptr<char>, length: i64, time: ptr<HttpTransfer>) -> bool:
    let done: i64 = 0
    while done < length:
        if http_transfer_remaining(time) < 0: return false
        let n: i64 = read(js.fd, bytes + done, length - done)
        if n == -4: continue
        if n == HTTP_EAGAIN:
            if http_wait(js.fd, HTTP_POLLIN as i16, time) < 0: return false
        elif n <= 0: return false
        else: done += n
    return true

unsafe fn browser_js_read_reply(js: ptr<BrowserJs>, time: ptr<HttpTransfer>, reply: ptr<BrowserJsReply>) -> i64:
    let frame: ByteBuffer
    defer bytes_free(&frame)
    for probe in 0..BROWSER_JS_CSS_QUERIES + 1:
        let length: i64 = 0
        if not browser_js_read(js, (&length) as ptr<char>, 8, time): return -5
        let size: i64 = browser_js_reply_size(length)
        if size < 0: return size
        if bytes_reserve(&frame, size + 1) < 0: return -12
        let data: ptr<char> = frame.data as ptr<char>
        if not browser_js_read(js, data, size, time): return -5
        if length >= 0: return browser_js_parse_reply(js, data, size, reply)
        if probe == BROWSER_JS_CSS_QUERIES: return -7
        let answer: i64 = browser_js_css_probe(js, data, size)
        if answer < 0: return answer
        if not browser_js_send(js, (&answer) as ptr<char>, 8, time): return -5
    return -7

# CSS probes use a negative size; old workers still speak the unchanged reply format.
fn browser_js_reply_size(length: i64) -> i64:
    if length >= 16 and length <= BROWSER_JS_REPLY_LIMIT: return length
    if length <= -8 and length >= 0 - (8 + BROWSER_JS_CSS_BYTES): return 0 - length
    return -22

unsafe fn browser_js_css_probe(js: ptr<BrowserJs>, data: ptr<char>, size: i64) -> i64:
    let length: i64 = size - 8
    let property: i64 = (data as ptr<i64>)[0]
    if property == -3:
        if size != 24 or js.style_context == (0 as ptr<char>): return -22
        let slot: i64 = (data as ptr<i64>)[1]
        let key: i64 = (data as ptr<i64>)[2]
        if slot < 0 or slot >= js.target_count or key < 0 or key > 12: return -22
        let read_style: fnptr<(ptr<char>, i64, i64) -> i64> = js.style_read
        return read_style(js.style_context, js.targets[slot], key)
    if property < -2 or (property != -2 and (length == 0 or property >= length)) or not browser_js_valid_text(data + 8, length): return -22
    data[size] = '\0'
    if property == -2:
        let nodes: Buffer<CssMediaNode>
        defer buffer_free(&nodes)
        let query: i64 = css_media_parse(data + 8, 0, length, &nodes, CSS_MEDIA_TRUE)
        if query <= 0: return (query == CSS_MEDIA_TRUE) as i64
        let states: [4096]i8  # CSS_MEDIA_LIMIT
        css_media_evaluate(&nodes, &states[0], js.viewport_width, js.viewport_height)
        return css_media_matches(&states[0], query) as i64
    return web_supports_api(data + 8, length, property)

unsafe fn browser_js_parse_reply(js: ptr<BrowserJs>, data: ptr<char>, length: i64, reply: ptr<BrowserJsReply>) -> i64:
    if length < 16 or length > BROWSER_JS_REPLY_LIMIT: return -22
    let header: ptr<i64> = data as ptr<i64>
    if header[0] < 0 or header[0] > 1 or header[1] < 0 or header[1] > 1: return -22
    reply.script_error = header[0] == 1
    reply.prevent_default = header[1] == 1
    reply.text = 0 as ptr<CssTextOverrides>
    if length == 16: return 0
    let text: ptr<CssTextOverrides> = mmap(sizeof(CssTextOverrides)) as ptr<CssTextOverrides>
    if (text as i64) <= 0: return -12
    let status: i64 = browser_js_decode_edits(js, text, data, length)
    if status < 0:
        browser_js_text_free(text)
        return status
    reply.text = text
    return 0

unsafe fn browser_js_valid_text(data: ptr<char>, size: i64) -> bool:
    let i: i64 = 0
    while i < size:
        let prior: i64 = i
        let ch: i64 = utf8_next(data, &i, size)
        if ch == 0 or (ch == 0xfffd and i - prior == 1): return false
    return true

unsafe fn browser_js_decode_edits(js: ptr<BrowserJs>, text: ptr<CssTextOverrides>, data: ptr<char>, length: i64) -> i64:
    let pos: i64 = 16
    let slot: i64 = 0
    while pos < length:
        if length - pos < 16 or text.count >= CSS_TEXT_OVERRIDE_LIMIT: return -22
        let pair: ptr<i64> = (data + pos) as ptr<i64>
        let node: i64 = pair[0]
        let size: i64 = pair[1]
        pos += 16
        if size < 0 or size > CSS_OVERRIDE_BYTES or size > length - pos: return -22
        while slot < js.target_count and js.targets[slot] < node: slot += 1
        if slot == js.target_count or js.targets[slot] != node: return -22
        slot += 1
        let entry: ptr<CssTextOverride> = &text.entries[text.count]
        if not browser_js_valid_text(data + pos, size): return -22
        let i: i64 = 0
        while i < size:
            entry.text[i] = data[pos + i]
            i += 1
        entry.node = node
        entry.length = size
        text.count += 1
        text.total += size
        pos += size
    return 0

unsafe fn browser_js_inert(doc: ptr<BrowserJsDocument>, node: i64) -> bool:
    let parent: i64 = doc.nodes[node].parent
    while parent > 0:
        let tag: ptr<HtmlNode> = &doc.nodes[parent]
        if tag.name_start >= 0 and html_name_in(doc.source, tag.name_start, tag.name_length, "template noscript svg math textarea title xmp iframe noembed noframes plaintext"): return true
        parent = doc.nodes[parent].parent
    return false

unsafe fn browser_js_classic(doc: ptr<BrowserJsDocument>, node: ptr<HtmlNode>, source_length: i64) -> bool:
    if not html_name_equal(doc.source, node, "script"): return false
    let index: i64 = css_find_html_attribute(doc.source, node, doc.attributes, "type")
    if index < 0 or not doc.attributes[index].has_value: return true
    let type: [65]char
    let attr: ptr<HtmlAttribute> = &doc.attributes[index]
    let length: i64 = html_decode_range(doc.source as ptr<char>, source_length, attr.value_start, attr.value_length, &type[0], 65)
    if length < 0: return false
    let left: i64 = css_trim_start(&type[0], 0, length)
    let right: i64 = css_trim_end(&type[0], left, length)
    return left == right or http_frame_equal(&type[0], left, right, "text/javascript") or http_frame_equal(&type[0], left, right, "application/javascript")

unsafe fn browser_js_external_tag(doc: ptr<BrowserJsDocument>, node: ptr<HtmlNode>) -> bool:
    if node.name_start != node.raw_start + 1: return false
    # shortcut: don't ignore attributes that require different scheduling or verification.
    for i in node.attribute_start..node.attribute_start + node.attribute_count:
        let attr: ptr<HtmlAttribute> = &doc.attributes[i]
        if html_name_in(doc.source, attr.name_start, attr.name_length, "async defer nomodule integrity charset language event for"): return false
    return true

unsafe fn browser_js_external_allowed(doc: ptr<BrowserJsDocument>, source_length: i64, time: ptr<HttpTransfer>) -> bool:
    # shortcut: refuse external loads for bases and raw-text constructs our HTML parser cannot disambiguate.
    let source: ptr<char> = doc.source as ptr<char>
    for i in 0..source_length:
        if i % 4096 == 0 and http_transfer_remaining(time) < 0: return false
        if source[i] == 12 as char or (source[i] == '<' and html_match(source, i, source_length, "<![CDATA[")): return false
    for i in 1..doc.node_count:
        if i % 256 == 0 and http_transfer_remaining(time) < 0: return false
        let node: ptr<HtmlNode> = &doc.nodes[i]
        if node.kind != HTML_ELEMENT: continue
        if html_name_equal(doc.source, node, "base") and css_find_html_attribute(doc.source, node, doc.attributes, "href") >= 0: return false
        if node.first_child < 0 or not html_name_equal(doc.source, node, "script"): continue
        let child: ptr<HtmlNode> = &doc.nodes[node.first_child]
        let end: i64 = child.text_start + child.text_length
        for at in child.text_start..end:
            if at % 4096 == 0 and http_transfer_remaining(time) < 0: return false
            if source[at] == '<' and html_match(source, at, end, "<!--"): return false
    return true

unsafe fn browser_js_closed(doc: ptr<BrowserJsDocument>, node: ptr<HtmlNode>, source_length: i64) -> bool:
    let end: i64 = node.raw_start + node.raw_length
    if node.first_child >= 0:
        let child: ptr<HtmlNode> = &doc.nodes[node.first_child]
        if child.kind != HTML_TEXT_NODE or child.text_start != end: return false
        end += child.text_length
    let token: HtmlToken
    return html_next_range(doc.source as ptr<char>, source_length, &end, &token) == HTML_END_TAG and html_token_is(doc.source, &token, "script")

unsafe fn browser_js_targets(doc: ptr<BrowserJsDocument>, js: ptr<BrowserJs>, out: ptr<ByteBuffer>, time: ptr<HttpTransfer>) -> i64:
    let i: i64 = 1
    let source_length: i64 = __volt_strlen(doc.source)
    while i < doc.node_count and js.target_count < CSS_TEXT_OVERRIDE_LIMIT:
        if i % 256 == 0 and http_transfer_remaining(time) < 0: return HTTP_CANCELLED
        let node: ptr<HtmlNode> = &doc.nodes[i]
        if node.kind == HTML_ELEMENT and node.attribute_count > 0 and html_name_in(doc.source, node.name_start, node.name_length, "a article b blockquote button code div em footer h1 h2 h3 h4 h5 h6 header i label li main p pre section small span strong") and not browser_js_inert(doc, i):
            let attr: i64 = css_find_html_attribute(doc.source, node, doc.attributes, "id")
            if attr >= 0 and doc.attributes[attr].has_value:
                let id: [257]char
                let id_length: i64 = html_decode_range(doc.source as ptr<char>, source_length, doc.attributes[attr].value_start, doc.attributes[attr].value_length, &id[0], 257)
                if id_length > 0 and browser_js_valid_text(&id[0], id_length):
                    let text: [4097]char
                    let length: i64 = browser_js_initial_text(doc, i, &text[0], source_length)
                    if length >= 0:
                        let header: [3]i64 = [i, id_length, length]
                        if browser_js_append(out, (&header[0]) as ptr<char>, 24) < 0 or browser_js_append(out, &id[0], id_length) < 0 or browser_js_append(out, &text[0], length) < 0: return -12
                        js.targets[js.target_count] = i
                        js.target_count += 1
        i += 1
    return 0

unsafe fn browser_js_initial_text(doc: ptr<BrowserJsDocument>, node: i64, text: ptr<char>, source_length: i64) -> i64:
    # shortcut: only text-only elements until the bridge supports structural DOM edits.
    let used: i64 = 0
    let i: i64 = doc.nodes[node].first_child
    while i >= 0:
        let child: ptr<HtmlNode> = &doc.nodes[i]
        if child.kind != HTML_TEXT_NODE: return -22
        let added: i64 = html_decode_range(doc.source as ptr<char>, source_length, child.text_start, child.text_length, text + used, CSS_OVERRIDE_BYTES + 1 - used)
        if added < 0: return added
        used += added
        i = child.next_sibling
    return used

unsafe fn browser_js_append(buffer: ptr<ByteBuffer>, data: ptr<char>, length: i64) -> i64:
    let status: i64 = bytes_reserve(buffer, buffer.len + length)
    if status < 0: return status
    let i: i64 = 0
    while i < length:
        buffer.data[buffer.len + i] = data[i] as u8
        i += 1
    buffer.len += length
    return 0

unsafe fn browser_js_add_script(scripts: ptr<BrowserJsScripts>, data: ptr<char>, length: i64) -> i64:
    if length == 0: return 0
    if scripts.count == BROWSER_JS_SCRIPT_LIMIT or length > BROWSER_JS_CODE_BYTES - scripts.source_bytes: return -7
    if browser_js_append(&scripts.frames, (&length) as ptr<char>, 8) < 0 or browser_js_append(&scripts.frames, data, length) < 0: return -12
    scripts.count += 1
    scripts.source_bytes += length
    return 0

# Returns 0 on success or no script, 1 on JS exception, 2 if the sandbox/limits fail.
unsafe fn browser_js_begin(js: ptr<BrowserJs>, doc: ptr<BrowserJsDocument>, time: ptr<HttpTransfer>, scripts: ptr<BrowserJsScripts>) -> i64:
    js.completed_scripts = 0
    if scripts.count == 0: return 0
    let snapshot: ByteBuffer
    defer bytes_free(&snapshot)
    js.target_count = 0
    if browser_js_targets(doc, js, &snapshot, time) < 0 or http_transfer_remaining(time) < 0: return 2
    if browser_js_spawn(js) < 0: return 2
    let header: [3]i64 = [1, js.target_count, scripts.count]
    if not browser_js_send(js, (&header[0]) as ptr<char>, 24, time) or not browser_js_send(js, snapshot.data as ptr<char>, snapshot.len, time) or not browser_js_send(js, scripts.frames.data as ptr<char>, scripts.frames.len, time):
        browser_js_close(js)
        return 2
    let reply: BrowserJsReply
    if browser_js_read_reply(js, time, &reply) < 0 or http_transfer_remaining(time) < 0:
        browser_js_text_free(reply.text)
        browser_js_close(js)
        return 2
    js.text = reply.text
    if reply.script_error: return 1
    js.completed_scripts = scripts.count
    return 0

# Nonblocking progress on the window thread, at most one outstanding click per page.
unsafe fn browser_js_poll_click(js: ptr<BrowserJs>, click: ptr<BrowserJsClick>, reply: ptr<BrowserJsReply>) -> i64:
    let time: i64 = http_remaining_ms(click.deadline)
    if time < 0: return time
    let size: i64 = 8 * (click.request[0] + 1)
    if click.sent < size:
        let request: ptr<u8> = (&click.request[0]) as ptr<u8>
        let n: i64 = __volt_http_send(js.fd, request + click.sent, size - click.sent)
        if n == -4 or n == HTTP_EAGAIN: return 0
        if n <= 0: return -5
        click.sent += n
        if click.sent < size: return 0
    # Limit CSS parsing per UI iteration. An idle window waits on the worker's fd.
    for step in 0..4:
        if http_remaining_ms(click.deadline) < 0: return HTTP_TIMEOUT
        if click.received < 8:
            let n: i64 = read(js.fd, ((&click.length) as ptr<char>) + click.received, 8 - click.received)
            if n == -4 or n == HTTP_EAGAIN: return 0
            if n <= 0: return -5
            click.received += n
            if click.received < 8: return 0
            let size: i64 = browser_js_reply_size(click.length)
            if size < 0: return size
            if bytes_reserve(&click.frame, size + 1) < 0: return -12
        let size: i64 = abs(click.length)
        let used: i64 = click.received - 8
        if used < size:
            let n: i64 = read(js.fd, click.frame.data + used, size - used)
            if n == -4 or n == HTTP_EAGAIN: return 0
            if n <= 0: return -5
            click.received += n
            if click.received - 8 < size: return 0
        if click.length >= 0:
            let status: i64 = browser_js_parse_reply(js, click.frame.data as ptr<char>, size, reply)
            if status < 0: return status
            return 1
        if not click.probe_ready:
            if click.probes == BROWSER_JS_CSS_QUERIES: return -7
            click.probe_reply = browser_js_css_probe(js, click.frame.data as ptr<char>, size)
            if click.probe_reply < 0: return click.probe_reply
            click.probe_ready = true
        let answer: ptr<u8> = (&click.probe_reply) as ptr<u8>
        let n: i64 = __volt_http_send(js.fd, answer + click.probe_sent, 8 - click.probe_sent)
        if n == -4 or n == HTTP_EAGAIN: return 0
        if n <= 0: return -5
        click.probe_sent += n
        if click.probe_sent < 8: return 0
        click.probes += 1
        click.probe_sent = 0
        click.probe_ready = false
        click.received = 0
    return 0

unsafe fn browser_js_wait_click(js: ptr<BrowserJs>, click: ptr<BrowserJsClick>):
    let remaining: i64 = http_remaining_ms(click.deadline)
    if remaining < 0: return
    let events: i64 = HTTP_POLLIN
    if click.sent < 8 * (click.request[0] + 1) or click.probe_ready: events = HTTP_POLLOUT
    let fd: EventPollFd = EventPollFd(js.fd as i32, events as i16, 0 as i16)
    __volt_event_poll(&fd, 1, min(16, remaining))
