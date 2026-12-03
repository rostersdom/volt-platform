use browser_js

# Test-only entry point: execute upstream assertions through the regular CSS IPC.
const WPT_API_CODE_LIMIT: i64 = 262144

unsafe fn wpt_api_source(path: string, out: ptr<ByteBuffer>, limit: i64) -> i64:
    let fd: i64 = open(path, 0x80000, 0)
    if fd < 0: return fd
    defer close(fd)
    out.len = 0
    while true:
        let room: i64 = bytes_read_room(out, limit)
        if room < 0: return room
        let n: i64 = read(fd, out.data + out.len, room)
        if n == -4: continue
        if n < 0: return n
        if n == 0: return out.len
        if n > limit - out.len: return -7
        out.len += n
    return -5

unsafe fn wpt_api_run() -> i64:
    let count: i64 = argc() - 1
    if count < 1 or count > BROWSER_JS_SCRIPT_LIMIT: return -22
    let scripts: BrowserJsScripts
    defer bytes_free(&scripts.frames)
    let data: ByteBuffer
    defer bytes_free(&data)
    for i in 1..count + 1:
        let path: string = ""
        match arg_at(i):
            Ok(arg): path = arg
            Err(error): return -22
        let length: i64 = wpt_api_source(path, &data, WPT_API_CODE_LIMIT - scripts.source_bytes)
        if length <= 0: return -22
        if not browser_js_valid_text(data.data as ptr<char>, length): return -22
        if browser_js_append(&scripts.frames, (&length) as ptr<char>, 8) < 0 or browser_js_append(&scripts.frames, data.data as ptr<char>, length) < 0: return -12
        scripts.count += 1
        scripts.source_bytes += length
    let source: string = "<p id='wpt-result'></p>"
    let nodes: [3]HtmlNode
    let attrs: [1]HtmlAttribute
    let parsed: i64 = html_parse(source, &nodes[0], 3, &attrs[0], 1)
    if parsed != 2: return -22
    let doc: BrowserJsDocument = BrowserJsDocument(source, &nodes[0], &attrs[0], parsed)
    let js: BrowserJs
    defer browser_js_close(&js)
    js.viewport_width = 800
    js.viewport_height = 600
    let deadline: i64 = http_deadline_after(5000)
    if deadline < 0: return deadline
    let time: HttpTransfer = HttpTransfer(deadline, 0 as ptr<i32>, 0, 0, false, false)
    let status: i64 = browser_js_begin(&js, &doc, &time, &scripts)
    if status != 0: return -100 - status
    if js.text == (0 as ptr<CssTextOverrides>) or js.text.count != 1: return -61
    let output: ptr<CssTextOverride> = &js.text.entries[0]
    let written: i64 = 0
    while written < output.length:
        let n: i64 = write(1, &output.text[written], output.length - written)
        if n == -4: continue
        if n <= 0: return -5
        written += n
    return 0

fn main() -> i64:
    unsafe:
        let result: i64 = wpt_api_run()
        if result == 0: return 0
        print("VOLT WPT feature API status", result)
    return 1
