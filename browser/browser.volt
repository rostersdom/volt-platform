use browser_window
use process

unsafe native fn __volt_browser_setsid() -> i64:
{
    mov eax, 112
    syscall
}

unsafe native fn __volt_browser_open_devnull(path: ptr<char>) -> i64:
{
    mov esi, 2
    xor edx, edx
    mov eax, 2
    syscall
}

unsafe native fn __volt_browser_dup3(fd: i64, target: i64) -> i64:
{
    xor edx, edx
    mov eax, 292
    syscall
}

unsafe fn browser_open(path: string, check: bool, default_page: bool, scripts: bool, screenshot: string, foreground: bool) -> i64:
    let youtube: [26]char
    let target: string = path
    if browser_youtube_address(path, &youtube[0]): target = (&youtube[0]) as string
    let expanded: [8193]char
    if browser_target_with_scheme(target, &expanded[0]): target = (&expanded[0]) as string
    if browser_validate_target(target) < 0:
        put_err("browser: invalid or unsupported HTTP URL\n")
        return 2
    if not check and not foreground:
        let pid: i64 = __volt_process_fork()
        if pid > 0: return 0
        if pid == 0:
            __volt_browser_setsid()
            let devnull: i64 = __volt_browser_open_devnull("/dev/null" as ptr<char>)
            if devnull >= 0:
                __volt_browser_dup3(devnull, 0)
                __volt_browser_dup3(devnull, 1)
                __volt_browser_dup3(devnull, 2)
    let session: ptr<BrowserSession> = browser_session_new(scripts, not check or screenshot != "")
    if session == (0 as ptr<BrowserSession>): return 1
    defer browser_session_free(session)
    let source: string = "about:home"
    if check: source = target
    let opened: i64 = browser_tab_open(session, source, not check)
    if opened == -1002 and default_page:
        opened = browser_tab_open(session, "about:home", false)
    if opened < 0:
        if opened == -1001:
            put_err("browser: invalid or unsupported HTTP URL\n")
            return 2
        if opened == -1003: put_err("browser: HTTP redirect loop\n")
        elif opened == -1004: put_err("browser: HTTP redirect limit exceeded\n")
        elif opened == -1005: put_err("browser: unsupported HTTP Content-Encoding\n")
        elif opened == -1002: put_err("browser: cannot read local document\n")
        elif opened == -2: put_err("browser: unable to resolve HTTP hostname\n")
        elif opened == HTTP_TIMEOUT: put_err("browser: navigation timed out\n")
        elif opened == -90 or opened == -7: put_err("browser: document or response too large\n")
        elif browser_is_http_status(opened):
            let digits: [4]char
            browser_http_status_digits(opened, &digits[0])
            put_err("browser: HTTP status ")
            put_errnl((&digits[0]) as string)
        elif opened == -22 and browser_web_prefix(path) > 0: put_err("browser: invalid HTTP response\n")
        else: put_err("browser: unable to fetch or render document\n")
        return 1
    if not check:
        let result: i64 = browser_run_session(session, target)
        if result != 0: put_err("browser: cannot display the window\n")
        return result
    let tab: ptr<BrowserTab> = &session.tabs[0]
    if tab.scroll.offset > 0 and browser_paint_page(&tab.page, tab.pixels, tab.scroll.offset) != 0: return 1
    if screenshot != "":
        let surface: ptr<char> = cairo_image_surface_create_for_data(tab.pixels as ptr<char>, CAIRO_ARGB32, BROWSER_CONTROLLER_WIDTH as i32, BROWSER_CONTROLLER_HEIGHT as i32, (BROWSER_CONTROLLER_WIDTH * 4) as i32)
        defer cairo_surface_destroy(surface)
        if cairo_surface_write_to_png(surface, screenshot as ptr<char>) != 0:
            put_errnl("browser: unable to write PNG")
            return 1
    if tab.page.storage.js.notice == 1: put_errnl("browser: JavaScript exception")
    elif tab.page.storage.js.notice == 2: put_errnl("browser: JavaScript stopped or unavailable; page rendered without it")
    elif tab.page.storage.js.notice == BROWSER_JS_POLICY: put_errnl("browser: JavaScript disabled by page security policy")
    let pixels: i64 = BROWSER_CONTROLLER_WIDTH * BROWSER_CONTROLLER_HEIGHT
    let colored: i64 = 0
    let i: i64 = 0
    while i < pixels:
        if tab.pixels[i] != (0xff000000 | BROWSER_CANVAS_COLOR) as u32: colored += 1
        i += 1
    put_str("VOLT native viewer pixel check passed: ")
    put_int(colored)
    nl()
    return 0

fn browser_usage() -> i64:
    put_err("usage: browser [--js] [--no-js] [--foreground] [--check | --screenshot FILE.png] [local-file | HTTP(S)-URL | host]\n")
    put_err("  bare hosts open over https (localhost and IPv4 use http): browser github.com\n")
    put_err("  --foreground keeps the terminal attached (default detaches like a normal app)\n")
    put_err("  JavaScript is on by default in the window; use --no-js to disable it\n")
    return 2

fn main() -> i64:
    let count: i64 = argc()
    let check: bool = false
    let scripts: bool = false
    let nojs: bool = false
    let foreground: bool = false
    let path_given: bool = false
    let path: string = ""
    let screenshot: string = ""
    let i: i64 = 1
    while i < count:
        match arg_at(i):
            Ok(argument):
                if argument == "--check" and not check and not path_given:
                    check = true
                elif argument == "--js" and not scripts and not path_given:
                    scripts = true
                elif argument == "--no-js" and not nojs and not path_given:
                    nojs = true
                elif argument == "--foreground" and not foreground and not path_given:
                    foreground = true
                elif argument == "--screenshot" and not check and not path_given:
                    i += 1
                    match arg_at(i):
                        Ok(filename): screenshot = filename
                        Err(error): return browser_usage()
                    if screenshot == "" or screenshot[0] == '-': return browser_usage()
                    check = true
                elif argument == "--js" or argument == "--no-js" or argument == "--foreground" or argument == "--check" or argument == "--screenshot" or path_given:
                    return browser_usage()
                else:
                    path = argument
                    path_given = true
            Err(error): return 2
        i += 1
    if not path_given:
        path = "about:home"
        if check: path = "examples/page.html"
    if not check and not nojs: scripts = true
    unsafe: return browser_open(path, check, not path_given, scripts, screenshot, foreground)
