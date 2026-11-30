use browser_window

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
    print("browser tabs ok")
    return 0
