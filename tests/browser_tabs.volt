use browser_window

unsafe fn tabs_fixed_overlay(tab: ptr<BrowserTab>, canvas: ptr<BrowserCanvas>):
    let pane: BrowserRect = chrome_page(&tab.controls)
    if tab.page.layout_height != pane.h: panic("tab strip left a stale CSS viewport")
    if browser_render_document(canvas, &tab.page, pane, 1, tab.scroll.offset) != 0: panic("tab overlay paint")
    if cairo_image_surface_get_height(canvas.document_surface) as i64 != pane.h: panic("tab strip left a stale paint surface")
    cairo_surface_flush(canvas.document_surface)
    let target: [8193]char
    if browser_hit_test_view(&tab.page, tab.scroll.offset, 5, pane.h - 5, pane.h, &target[0]) <= 0 or (&target[0]) as string != "#control": panic("bottom control hit left the tab viewport")
    let stride: i64 = cairo_image_surface_get_stride(canvas.document_surface) / 4
    let pixels: ptr<u32> = cairo_image_surface_get_data(canvas.document_surface) as ptr<u32>
    if pixels[(pane.h - 5) * stride + 5] != 0xff008000 as u32: panic("bottom control did not paint at the tab edge")

unsafe fn tabs_fit_fixed_overlay():
    let session: ptr<BrowserSession> = browser_session_new(false, true)
    if session == (0 as ptr<BrowserSession>): panic("tab overlay session")
    defer browser_session_free(session)
    let canvas: BrowserCanvas
    defer browser_canvas_free(&canvas)
    if browser_tab_open(session, "about:home", true) != 0: panic("tab overlay first tab")
    let tab: ptr<BrowserTab> = &session.tabs[0]
    let source: string = "<style>body{margin:0}main{height:1000px}a{position:fixed;bottom:0;left:0;width:40px;height:20px;background:green}</style><main></main><a href='#control'></a>"
    if http_append_text(&tab.buffer, source) < 0 or bytes_push(&tab.buffer, 0 as u8) < 0: panic("tab overlay source")
    if browser_prepare_document(&tab.buffer, "controls.html", &tab.page, 640) != 0: panic("tab overlay layout")
    browser_fit_page(&tab.controls, &tab.controller, 1, false)
    let single: i64 = browser_view_height(&tab.controls)
    if not browser_session_key(session, SDL_KEY_NEW_TAB, false): panic("tab overlay new tab")
    if not browser_session_select(session, 0): panic("tab overlay selection")
    if browser_view_height(&tab.controls) >= single: panic("second tab did not shrink the pane")
    tabs_fixed_overlay(tab, &canvas)
    if not browser_session_select(session, 1) or not browser_session_close_current(session): panic("tab overlay close")
    if browser_view_height(&tab.controls) != single: panic("closing second tab did not restore the pane")
    # Rendering reuses the same window canvas as the viewport grows.
    tabs_fixed_overlay(tab, &canvas)

fn main() -> i64:
    unsafe:
        let session: ptr<BrowserSession> = browser_session_new(false, true)
        if session == (0 as ptr<BrowserSession>): return 1
        let first: i64 = browser_tab_open(session, "about:home", true)
        if first != 0 or session.count != 1: return 2
        let second: i64 = browser_tab_open(session, "examples/page.html", false)
        if second != 1 or session.count != 2: return 3
        if session.current != 0: return 4
        browser_session_sync(session)
        let active: ptr<BrowserControls> = &session.tabs[0].controls
        if active.tab_count != 2 or active.tab_current != 0: return 5
        if active.tab_slots[0] != 0 or active.tab_slots[1] != 1: return 6
        if not browser_session_select(session, 1) or session.current != 1: return 7
        browser_session_sync(session)
        let other: ptr<BrowserControls> = &session.tabs[1].controls
        if other.tab_count != 2 or other.tab_current != 1: return 8
        if other.tab_slots[0] != 0 or other.tab_slots[1] != 1: return 9
        if not browser_session_close_current(session) or session.count != 1: return 10
        if session.current != 0: return 11
        if browser_session_close_current(session): return 12
        if not browser_session_key(session, SDL_KEY_NEW_TAB, false) or session.current != second: return 13
        if not chrome_is_home(&session.tabs[second].page) or session.tabs[second].controls.history.count != 1: return 14
        browser_session_free(session)
        tabs_fit_fixed_overlay()
    print("browser tabs ok")
    return 0
