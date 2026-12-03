use browser_controller

# Use the real loader and renderer at WPT's default CSS viewport.
unsafe fn css_wpt_frame(source: string, output: string, scripts: i64) -> i64:
    let page: BrowserPage
    if browser_page_allocate(&page) == (0 as ptr<BrowserPageStorage>): return -12
    defer browser_page_free(page.storage)
    page.visual = true
    page.scripts_enabled = scripts > 0
    let bytes: ByteBuffer
    defer bytes_free(&bytes)
    let deadline: i64 = http_deadline_after(HTTP_DEFAULT_TIMEOUT_MS)
    if deadline < 0: return deadline
    let transfer: HttpTransfer = HttpTransfer(deadline, 0 as ptr<i32>, BROWSER_HTTP_RESPONSE_LIMIT, HTML_DOCUMENT_LIMIT, false, false)
    let viewport: BrowserViewport = BrowserViewport(800, 600)
    let loaded: i64 = browser_load_candidate(&page, &bytes, source, -1, viewport, &transfer)
    if loaded != 0: return loaded
    if scripts > 0 and (page.storage.js.notice != 0 or page.storage.js.completed_scripts != scripts):
        print("VOLT WPT script state", page.storage.js.notice, "completed", page.storage.js.completed_scripts, "expected", scripts)
        return -61
    let surface: ptr<char> = cairo_image_surface_create(CAIRO_ARGB32, 800, 600)
    defer cairo_surface_destroy(surface)
    let scroll: PaintScrollState = PaintScrollState(0, paint_scroll_max(page.document_height, viewport.height))
    browser_scroll_to_fragment(&page, &scroll)
    let painted: i64 = browser_draw_document(surface, &page, BrowserRect(0, scroll.offset, viewport.width, viewport.height), 1)
    if painted != 0: return painted
    return cairo_surface_write_to_png(surface, output as ptr<char>) as i64

fn main() -> i64:
    if argc() < 3 or argc() > 4: return 2
    let scripts: i64 = 0
    if argc() == 4:
        match arg_at(3):
            Ok(raw):
                unsafe:
                    let length: i64 = __volt_strlen(raw)
                    if length < 1 or length > 2: return 2
                    for index in 0..length:
                        if raw[index] < '0' or raw[index] > '9': return 2
                        scripts = scripts * 10 + raw[index] as i64 - 48
            Err(error): return 2
        if scripts < 1 or scripts > BROWSER_JS_SCRIPT_LIMIT: return 2
    match arg_at(1):
        Ok(source):
            match arg_at(2):
                Ok(output):
                    unsafe:
                        let result: i64 = css_wpt_frame(source, output, scripts)
                        if result == 0: return 0
                        print("VOLT WPT render status", result)
                Err(error): return 2
        Err(error): return 2
    return 1
