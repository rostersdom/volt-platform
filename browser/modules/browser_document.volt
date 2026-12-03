use browser_graphics
use browser_engine
use browser_shadows
use utf8
use http
use math

const WEB_ANIMATION_LIVE: i64 = -2
const WEB_ANIMATION_NO_TRANSITION: i64 = -1

unsafe fn browser_draw_text_run(cr: ptr<char>, layout: ptr<char>, text: ptr<char>, length: i64, fragment: ptr<CssFlowFragment>, view: BrowserRect):
    let x: i64 = fragment.x
    let y: i64 = fragment.y - view.y
    let clip_y: i64 = fragment.clip_y - view.y
    let right: i64 = min(view.w, fragment.clip_x + fragment.clip_width)
    if x >= right or y >= view.h or y + 16 <= 0: return
    let top: i64 = max(0, max(y, clip_y))
    let bottom: i64 = min(view.h, min(y + 16, clip_y + fragment.clip_height))
    if top >= bottom: return
    let count: i64 = 0
    let bytes: i64 = 0
    while bytes < length and count * 6 < right - x:
        utf8_next(text, &bytes, length)
        count += 1
    if count == 0: return
    pango_layout_set_text(layout, text, bytes as i32)
    let measured: i32 = 0
    pango_layout_get_size(layout, &measured, 0 as ptr<i32>)
    if measured <= 0: return
    # Match the VOLT layout's six units per character, including font fallback.
    let advance: i64 = count * 6
    cairo_save(cr)
    cairo_rectangle(cr, x as f64, top as f64, min(right - x, advance) as f64, (bottom - top) as f64)
    cairo_clip(cr)
    chrome_color(cr, fragment.color_rgb)
    cairo_translate(cr, x as f64, (y + 1) as f64)
    cairo_scale(cr, ((advance * PANGO_SCALE) as f64) / (measured as f64), 1.0)
    cairo_move_to(cr, 0.0, 0.0)
    pango_cairo_show_layout(cr, layout)
    cairo_restore(cr)

unsafe fn browser_animation_elapsed(visual: ptr<BrowserVisual>, start: bool) -> i64:
    if visual.animation_epoch == 0 and not start: return -1
    let now: i64 = http_now_ms()
    if now < 0: return -1
    if visual.animation_epoch == 0: visual.animation_epoch = now + 1
    return max(0, min(now - (visual.animation_epoch - 1), WEB_ANIMATION_MAX_ELAPSED))

unsafe fn browser_transition_retire(visual: ptr<BrowserVisual>, elapsed: i64):
    let effects: ptr<WebTransition> = buffer_data(&visual.transitions)
    let kept: i64 = 0
    for i in 0..buffer_len(&visual.transitions):
        if elapsed < web_transition_end(effects[i]):
            effects[kept] = effects[i]
            kept += 1
    visual.transitions.storage.len = kept * sizeof(WebTransition)

unsafe fn browser_render_document(canvas: ptr<BrowserCanvas>, page: ptr<BrowserPage>, pane: BrowserRect, zoom: i64, offset: i64) -> i64:
    let surface: ptr<char> = canvas.document_surface
    if surface != (0 as ptr<char>) and (cairo_image_surface_get_width(surface) as i64 != pane.w or cairo_image_surface_get_height(surface) as i64 != pane.h):
        cairo_surface_destroy(surface)
        canvas.document_surface = 0 as ptr<char>
    if canvas.document_surface == (0 as ptr<char>):
        canvas.document_surface = cairo_image_surface_create(CAIRO_ARGB32, pane.w as i32, pane.h as i32)
    let view: BrowserRect = BrowserRect(0, offset, pane.w / zoom, pane.h / zoom)
    if page.visual:
        let visual: ptr<BrowserVisual> = &page.storage.visual
        if buffer_len(&visual.sheet.keyframes) > 0 or buffer_len(&visual.transitions) > 0:
            let elapsed: i64 = browser_animation_elapsed(visual, true)
            if elapsed >= 0:
                browser_transition_retire(visual, elapsed)
                return browser_draw_document_at(canvas.document_surface, page, view, zoom, elapsed, &visual.animation_next)
        visual.animation_next = 0
    return browser_draw_document(canvas.document_surface, page, view, zoom)

unsafe fn browser_animation_due(page: ptr<BrowserPage>) -> bool:
    if not page.visual or page.storage.visual.animation_next == 0: return false
    let visual: ptr<BrowserVisual> = &page.storage.visual
    return browser_animation_elapsed(visual, false) >= visual.animation_next

unsafe fn browser_animation_paint(page: ptr<BrowserPage>, elapsed: i64, next: ptr<i64>) -> ptr<WebAnimationPaint>:
    let visual: ptr<BrowserVisual> = &page.storage.visual
    let count: i64 = buffer_len(&visual.sheet.keyframes)
    let transitions: i64 = buffer_len(&visual.transitions)
    if (count == 0 and transitions == 0) or buffer_reserve(&visual.animation_paint, page.node_count) < 0: return 0 as ptr<WebAnimationPaint>
    let paint: ptr<WebAnimationPaint> = buffer_data(&visual.animation_paint)
    let frames: ptr<WebKeyframes> = buffer_data(&visual.sheet.keyframes)
    let styles: ptr<BrowserStyle> = buffer_data(&visual.styles)
    let effects: ptr<WebTransition> = buffer_data(&visual.transitions)
    let at: i64 = 0
    let budget: i64 = 256
    for i in 0..page.node_count:
        let style: ptr<BrowserStyle> = &styles[i]
        let color: i64 = style.color
        let background: i64 = style.background
        if i > 0:
            let parent: i64 = page.nodes[i].parent
            if style.paint_color_inherited: color = paint[parent].color
            if style.paint_background_inherited: background = paint[parent].background
        let frame: i64 = style.animation[WEB_ANIMATION_NAME]
        let animated: i64 = 0
        if budget > 0 and frame > 0 and frame <= count and not page.boxes[i].hidden:
            let keyframes: ptr<WebKeyframes> = &frames[frame - 1]
            let ink: bool = (keyframes.properties & WEB_KEYFRAME_COLOR) != 0 and not style.paint_color_important
            let surface: bool = (keyframes.properties & WEB_KEYFRAME_BACKGROUND) != 0 and not style.paint_background_important
            if ink or surface:
                # shortcut: bound per-frame interpolation until animations are indexed by visible elements.
                budget -= 1
                let progress: i64 = web_animation_progress(&style.animation[0], elapsed, next)
                let timing: i64 = style.animation[WEB_ANIMATION_TIMING]
                if progress >= 0:
                    if ink:
                        animated |= WEB_KEYFRAME_COLOR
                        color = web_animation_color(keyframes, progress, timing, color, false)
                    if surface:
                        animated |= WEB_KEYFRAME_BACKGROUND
                        background = web_animation_color(keyframes, progress, timing, background, true)
        while at < transitions and effects[at].node == i:
            let effect: WebTransition = effects[at]
            let progress: i64 = web_transition_progress(effect, min(elapsed, WEB_ANIMATION_MAX_ELAPSED), next)
            # A keyframe animation supplying this property masks the transition, not its timeline.
            if progress >= 0 and (animated & (1 << effect.property)) == 0 and not page.boxes[i].hidden:
                let value: i64 = web_animation_mix(effect.source, effect.target, progress)
                if effect.property == 0: color = value
                else: background = value
            at += 1
        paint[i] = WebAnimationPaint(color, background)
    return paint

unsafe fn browser_draw_document(surface: ptr<char>, page: ptr<BrowserPage>, view: BrowserRect, zoom: i64) -> i64:
    # Screenshots sample the deterministic first frame.
    let next: i64 = 0
    return browser_draw_document_at(surface, page, view, zoom, 0, &next)

unsafe fn browser_draw_document_at(surface: ptr<char>, page: ptr<BrowserPage>, view: BrowserRect, zoom: i64, elapsed: i64, next: ptr<i64>) -> i64:
    next[0] = 0
    if cairo_surface_status(surface) != 0: return -12
    let cr: ptr<char> = cairo_create(surface)
    defer cairo_destroy(cr)
    if cairo_status(cr) != 0: return -12
    chrome_color(cr, BROWSER_CANVAS_COLOR)
    cairo_paint(cr)
    cairo_scale(cr, zoom as f64, zoom as f64)
    cairo_rectangle(cr, 0.0, 0.0, view.w as f64, view.h as f64)
    cairo_clip(cr)
    let layout: ptr<char> = pango_cairo_create_layout(cr)
    if layout == (0 as ptr<char>): return -12
    defer g_object_unref(layout)
    let font: ptr<char> = pango_font_description_new()
    if font == (0 as ptr<char>): return -12
    defer pango_font_description_free(font)
    pango_layout_set_single_paragraph_mode(layout, 1)
    if page.visual:
        pango_context_set_round_glyph_positions(pango_layout_get_context(layout), 0)
        let metrics: WebMetrics = WebMetrics(layout, font, 0, 0, 0 as i32, 0 as i32)
        let positions: ptr<WebScrollPosition> = browser_scroll_origins(page, view.y)
        let paint: ptr<WebAnimationPaint> = browser_animation_paint(page, elapsed, next)
        let transforms: ptr<WebTransform>
        let projected: i64 = browser_project_transforms(page, positions, view.y, &transforms)
        if projected < 0: return projected
        browser_draw_visual(cr, &metrics, page, view, zoom, paint, positions, transforms)
        if cairo_status(cr) != 0: return -22
        return 0
    pango_font_description_set_family(font, "Noto Sans Mono, DejaVu Sans Mono, Monospace" as ptr<char>)
    pango_font_description_set_absolute_size(font, 10.5 * (PANGO_SCALE as f64))
    pango_layout_set_font_description(layout, font)

    # Preserve the VOLT painter's background/text order when boxes overlap.
    let node: i64 = 1
    let at: i64 = 0
    while node < page.node_count:
        let box: ptr<CssLayoutBox> = &page.boxes[node]
        let background: i64 = page.styles[node].background_rgb
        if not box.hidden and page.nodes[node].kind == HTML_ELEMENT and background >= 0:
            let top: i64 = max(0, box.y - view.y)
            let bottom: i64 = min(view.h, box.y - view.y + box.height)
            if top < bottom: chrome_box(cr, BrowserRect(box.x, top, box.width, bottom - top), 0, background, -1)
        while at < page.fragment_count and page.fragments[at].node_index == node:
            let first: ptr<CssFlowFragment> = &page.fragments[at]
            let last: ptr<CssFlowFragment> = first
            at += 1
            # Adjacent words on a text node's line share a color and clip box.
            while at < page.fragment_count and page.fragments[at].node_index == node and page.fragments[at].y == first.y:
                last = &page.fragments[at]
                at += 1
            if not box.hidden:
                let length: i64 = last.byte_start + last.byte_length - first.byte_start
                browser_draw_text_run(cr, layout, page.flow_text + first.byte_start, length, first, view)
        node += 1
    if cairo_status(cr) != 0: return -22
    return 0

unsafe fn browser_canvas_background(page: ptr<BrowserPage>, styles: ptr<BrowserStyle>, paint: ptr<WebAnimationPaint>) -> i64:
    let node: i64 = page.nodes[0].first_child
    while node > 0:
        let html: bool = html_name_equal(page.source, &page.nodes[node], "html")
        if html or html_name_equal(page.source, &page.nodes[node], "body"):
            let background: i64 = styles[node].background
            if paint != (0 as ptr<WebAnimationPaint>): background = paint[node].background
            if not page.boxes[node].hidden and styles[node].display != WEB_BOXLESS and (background >= 0 or styles[node].gradient[0] != 0): return node
            if html:
                node = page.nodes[node].first_child
                continue
        node = page.nodes[node].next_sibling
    return -1

unsafe fn browser_background(cr: ptr<char>, style: ptr<BrowserStyle>, rect: BrowserRect):
    if style.background >= 0:
        web_color_source(cr, style.background)
        cairo_paint(cr)
    let direction: i64 = style.gradient[0]
    if direction == 0: return
    let w: f64 = rect.w as f64
    let h: f64 = rect.h as f64
    let dx: f64 = 0.0
    let dy: f64 = 0.0
    if direction > 0:
        let angle: f64 = ((direction - 1) as f64) * 0.000174532925199433
        dx = sin(angle)
        dy = 0.0 - cos(angle)
    else:
        let length: f64 = sqrt(w * w + h * h)
        dx = h / length
        dy = w / length
        if direction == -3 or direction == -4: dx = 0.0 - dx
        if direction == -1 or direction == -4: dy = 0.0 - dy
    let span: f64 = (abs(dx) * w + abs(dy) * h) / 2.0
    let x: f64 = (rect.x as f64) + w / 2.0
    let y: f64 = (rect.y as f64) + h / 2.0
    let pattern: ptr<char> = cairo_pattern_create_linear(x - dx * span, y - dy * span, x + dx * span, y + dy * span)
    defer cairo_pattern_destroy(pattern)
    let i: i64 = 1
    while i <= 4 and style.gradient[i] != 0:
        let stop: i64 = style.gradient[i]
        let color: i64 = stop % WEB_STOP_SCALE
        if color == 4294967296: color = -1
        cairo_pattern_add_color_stop_rgba(pattern, ((stop / WEB_STOP_SCALE - 1) as f64) / 10000.0, (((color >> 16) & 255) as f64) / 255.0, (((color >> 8) & 255) as f64) / 255.0, ((color & 255) as f64) / 255.0, (web_alpha(color) as f64) / 255.0)
        i += 1
    cairo_set_source(cr, pattern)
    cairo_paint(cr)

unsafe fn browser_draw_border(cr: ptr<char>, style: ptr<BrowserStyle>, rect: BrowserRect, radius: i64):
    let widths: [4]i64
    let inks: [4]i64
    let same_ink: bool = true
    let painted: bool = false
    let thickest: i64 = 0
    for side in 0..4:
        widths[side] = web_border_edge(style, side)
        inks[side] = style.border_color[side]
        if inks[side] == WEB_CURRENT_COLOR: inks[side] = style.color
        if widths[side] > 0 and inks[side] >= 0: painted = true
        if inks[side] != inks[0]: same_ink = false
        thickest = max(thickest, widths[side])
    if not painted: return
    let right: i64 = rect.x + rect.w
    let bottom: i64 = rect.y + rect.h
    let left_edge: i64 = min(right, rect.x + widths[3])
    let top_edge: i64 = min(bottom, rect.y + widths[0])
    let right_edge: i64 = max(left_edge, right - widths[1])
    let bottom_edge: i64 = max(top_edge, bottom - widths[2])
    let inside: BrowserRect = BrowserRect(left_edge, top_edge, right_edge - left_edge, bottom_edge - top_edge)
    cairo_save(cr)
    defer cairo_restore(cr)
    cairo_set_fill_rule(cr, CAIRO_FILL_EVEN_ODD)
    browser_box_path(cr, rect, radius)
    # shortcut: unequal rounded borders use one inner radius until elliptical corners are supported.
    if inside.w > 0 and inside.h > 0: browser_box_path(cr, inside, max(0, radius - thickest))
    if same_ink:
        web_color_source(cr, inks[0])
        cairo_fill(cr)
        return
    cairo_clip(cr)
    let outer_x: [4]i64 = [rect.x, right, right, rect.x]
    let outer_y: [4]i64 = [rect.y, rect.y, bottom, bottom]
    let inner_x: [4]i64 = [left_edge, right_edge, right_edge, left_edge]
    let inner_y: [4]i64 = [top_edge, top_edge, bottom_edge, bottom_edge]
    for side in 0..4:
        if widths[side] == 0 or inks[side] < 0: continue
        let next: i64 = (side + 1) % 4
        cairo_move_to(cr, outer_x[side] as f64, outer_y[side] as f64)
        cairo_line_to(cr, outer_x[next] as f64, outer_y[next] as f64)
        cairo_line_to(cr, inner_x[next] as f64, inner_y[next] as f64)
        cairo_line_to(cr, inner_x[side] as f64, inner_y[side] as f64)
        cairo_close_path(cr)
        web_color_source(cr, inks[side])
        cairo_fill(cr)

unsafe fn browser_draw_visual_box(cr: ptr<char>, style: ptr<BrowserStyle>, rect: BrowserRect, clip: BrowserRect, skip_background: bool, shadow_budget: ptr<i64>, math: ptr<WebMathView>):
    if rect.w <= 0 or rect.h <= 0: return
    let radius: i64 = web_pixels(style.radius, rect.w, math)
    browser_shadow(cr, style, rect, radius, clip, shadow_budget)
    if rect.y >= clip.y + clip.h or rect.y + rect.h <= clip.y or rect.x >= clip.x + clip.w or rect.x + rect.w <= clip.x: return
    if not skip_background and (style.background >= 0 or style.gradient[0] != 0):
        cairo_save(cr)
        browser_box_path(cr, rect, radius)
        cairo_clip(cr)
        browser_background(cr, style, rect)
        cairo_restore(cr)
    browser_draw_border(cr, style, rect, radius)

unsafe fn browser_draw_replaced(cr: ptr<char>, frame: BrowserVideoFrame, rect: BrowserRect, border: BrowserRect, radius: i64, fit: i64):
    cairo_save(cr)
    defer cairo_restore(cr)
    cairo_rectangle(cr, rect.x as f64, rect.y as f64, rect.w as f64, rect.h as f64)
    cairo_clip(cr)
    if radius > 0:
        browser_box_path(cr, border, radius)
        cairo_clip(cr)
    let width: f64 = rect.w as f64
    let height: f64 = rect.h as f64
    let sx: f64 = width / (frame.width as f64)
    let sy: f64 = height / (frame.height as f64)
    if fit != 0:
        let scale: f64 = min(sx, sy)
        if fit == 2: scale = max(sx, sy)
        elif fit == 3: scale = 1.0
        elif fit == 4: scale = min(1.0, scale)
        sx = scale
        sy = scale
    cairo_translate(cr, (rect.x as f64) + (width - (frame.width as f64) * sx) / 2.0, (rect.y as f64) + (height - (frame.height as f64) * sy) / 2.0)
    cairo_scale(cr, sx, sy)
    cairo_set_source_surface(cr, frame.surface, 0.0, 0.0)
    cairo_pattern_set_extend(cairo_get_source(cr), CAIRO_EXTEND_PAD)
    cairo_rectangle(cr, 0.0, 0.0, frame.width as f64, frame.height as f64)
    cairo_fill(cr)

unsafe fn browser_draw_video(cr: ptr<char>, metrics: ptr<WebMetrics>, page: ptr<BrowserPage>, node: i64, style: ptr<BrowserStyle>, rect: BrowserRect, media: BrowserRect, math: ptr<WebMathView>):
    if media.w <= 0 or media.h <= 0: return
    let radius: i64 = web_pixels(style.radius, rect.w, math)
    let video: ptr<BrowserVideo> = &page.storage.visual.video
    let phase: i64 = 0
    if video.node == node: phase = video.phase
    if phase > 0 and video.image.surface != (0 as ptr<char>):
        browser_draw_replaced(cr, video.image, media, rect, radius, style.object_fit)
    else:
        let poster: ptr<BrowserImage> = browser_image_at(&page.storage.visual.images, node)
        if poster != (0 as ptr<BrowserImage>):
            browser_draw_replaced(cr, BrowserVideoFrame(poster.surface, poster.width, poster.height), media, rect, radius, style.object_fit)
    if media.w < 34 or media.h < 28: return
    let label: string = "Смотреть видео"
    if phase == BROWSER_VIDEO_LOADING: label = "Загрузка…"
    elif phase == BROWSER_VIDEO_PLAYING: label = "Пауза"
    elif phase == BROWSER_VIDEO_PAUSED: label = "Продолжить"
    elif phase == BROWSER_VIDEO_ENDED: label = "Смотреть снова"
    elif phase == BROWSER_VIDEO_FAILED:
        label = "Видео недоступно"
        if video.message != "": label = video.message
    let badge: BrowserRect = BrowserRect(media.x + 8, media.y + media.h - 34, min(media.w - 16, 164), 26)
    if phase == 0 or phase == BROWSER_VIDEO_LOADING or phase == BROWSER_VIDEO_FAILED:
        badge = BrowserRect(media.x + (media.w - badge.w) / 2, media.y + (media.h - badge.h) / 2, badge.w, badge.h)
    cairo_save(cr)
    defer cairo_restore(cr)
    browser_box_path(cr, rect, radius)
    cairo_clip(cr)
    if (phase == BROWSER_VIDEO_PLAYING or phase == BROWSER_VIDEO_PAUSED or phase == BROWSER_VIDEO_ENDED) and video.duration_ms > 0 and media.w > 64 and media.h >= 44:
        let track: BrowserRect = BrowserRect(media.x + 8, media.y + media.h - 6, media.w - 16, 3)
        browser_box_path(cr, track, 1)
        cairo_set_source_rgba(cr, 1.0, 1.0, 1.0, 0.42)
        cairo_fill(cr)
        track.w = min(video.position_ms, video.duration_ms) * track.w / video.duration_ms
        if track.w > 0:
            browser_box_path(cr, track, 1)
            chrome_color(cr, 0x79edd3)
            cairo_fill(cr)
    browser_box_path(cr, badge, 13)
    cairo_set_source_rgba(cr, 0.025, 0.043, 0.09, 0.84)
    cairo_fill(cr)
    let label_style: BrowserStyle
    label_style.font = 13
    label_style.family = 3
    label_style.weight = 600
    web_set_font(metrics, &label_style)
    pango_layout_set_text(metrics.layout, label as ptr<char>, -1)
    let width: i32 = 0
    let height: i32 = 0
    pango_layout_get_size(metrics.layout, &width, &height)
    let text_width: i64 = (width as i64) / PANGO_SCALE
    let text_height: i64 = (height as i64) / PANGO_SCALE
    cairo_rectangle(cr, badge.x as f64, badge.y as f64, badge.w as f64, badge.h as f64)
    cairo_clip(cr)
    chrome_color(cr, 0xffffff)
    cairo_move_to(cr, (badge.x + max(4, (badge.w - text_width) / 2)) as f64, (badge.y + (badge.h - text_height) / 2) as f64)
    pango_cairo_show_layout(cr, metrics.layout)

unsafe fn browser_draw_visual_run(cr: ptr<char>, metrics: ptr<WebMetrics>, page: ptr<BrowserPage>, run: ptr<CssFlowFragment>, style: ptr<BrowserStyle>, top: i64, right: i64, clip: BrowserRect, math: ptr<WebMathView>, color: i64):
    if run.byte_length == 0:
        let box: ptr<CssLayoutBox> = &page.boxes[run.node_index]
        let rect: BrowserRect = BrowserRect(box.x, box.y + top - run.y, box.width, box.height)
        let media: BrowserRect = BrowserRect(run.x, top, run.advance, run.line_height)
        if html_name_equal(page.source, &page.nodes[run.node_index], "video"):
            browser_draw_video(cr, metrics, page, run.node_index, style, rect, media, math)
            return
        let image: ptr<BrowserImage> = browser_image_at(&page.storage.visual.images, run.node_index)
        if image == (0 as ptr<BrowserImage>): return
        media.x += run.image_edges.left as i64
        media.y += run.image_edges.top as i64
        media.w -= (run.image_edges.left as i64) + (run.image_edges.right as i64)
        media.h -= (run.image_edges.top as i64) + (run.image_edges.bottom as i64)
        if media.w <= 0 or media.h <= 0 or media.x >= right: return
        cairo_save(cr)
        cairo_rectangle(cr, media.x as f64, media.y as f64, min(media.w, right - media.x) as f64, media.h as f64)
        cairo_clip(cr)
        browser_draw_replaced(cr, BrowserVideoFrame(image.surface, image.width, image.height), media, rect, web_pixels(style.radius, rect.w, math), style.object_fit)
        cairo_restore(cr)
        return
    web_set_font(metrics, style)
    pango_layout_set_text(metrics.layout, page.flow_text + run.byte_start, run.byte_length as i32)
    let ascent: f64 = (pango_layout_get_baseline(metrics.layout) as f64) / (PANGO_SCALE as f64)
    let baseline: i64 = top + run.baseline
    let clipped: bool = run.x + run.advance > right
    if clipped:
        cairo_save(cr)
        cairo_rectangle(cr, run.x as f64, clip.y as f64, (right - run.x) as f64, clip.h as f64)
        cairo_clip(cr)
    web_color_source(cr, color)
    cairo_move_to(cr, run.x as f64, (baseline as f64) - ascent)
    pango_cairo_show_layout(cr, metrics.layout)
    if style.underline and run.advance > 0:
        cairo_rectangle(cr, run.x as f64, (baseline + 1) as f64, run.advance as f64, max(1, style.font / 18) as f64)
        cairo_fill(cr)
    if clipped: cairo_restore(cr)

unsafe fn browser_transform_clip(transform: ptr<WebTransform>, view: BrowserRect) -> BrowserRect:
    # Cull against inverse-mapped bounds; the actual Cairo clip stays in device space.
    let a: WebPoint = web_transform_unproject(transform, WebPoint(0.0, 0.0))
    let b: WebPoint = web_transform_unproject(transform, WebPoint(view.w as f64, 0.0))
    let c: WebPoint = web_transform_unproject(transform, WebPoint(0.0, view.h as f64))
    let d: WebPoint = web_transform_unproject(transform, WebPoint(view.w as f64, view.h as f64))
    let limit: f64 = 1000000000000.0
    let x: i64 = floor(clamp(min(min(a.x, b.x), min(c.x, d.x)), 0.0 - limit, limit))
    let y: i64 = floor(clamp(min(min(a.y, b.y), min(c.y, d.y)), 0.0 - limit, limit))
    let right: i64 = ceil(clamp(max(max(a.x, b.x), max(c.x, d.x)), 0.0 - limit, limit))
    let bottom: i64 = ceil(clamp(max(max(a.y, b.y), max(c.y, d.y)), 0.0 - limit, limit))
    return BrowserRect(x, y, right - x, bottom - y)

unsafe fn browser_draw_clip(cr: ptr<char>, box: BrowserRect, axes: i64, radius: i64, transform: ptr<WebTransform>) -> bool:
    if ((axes & 1) != 0 and box.w == 0) or ((axes & 2) != 0 and box.h == 0): return false
    if transform != (0 as ptr<WebTransform>):
        if transform.owner < 0: return false
        if transform.owner > 0: cairo_transform(cr, &transform.matrix)
    let left: f64 = box.x as f64
    let top: f64 = box.y as f64
    let right: f64 = (box.x + box.w) as f64
    let bottom: f64 = (box.y + box.h) as f64
    if axes != 3:
        # Bound the unclipped axis by the existing clip in this owner's coordinate space.
        cairo_clip_extents(cr, &left, &top, &right, &bottom)
        if (axes & 1) != 0:
            left = box.x as f64
            right = (box.x + box.w) as f64
        else:
            top = box.y as f64
            bottom = (box.y + box.h) as f64
    if left >= right or top >= bottom: return false
    if axes == 3 and radius > 0: browser_box_path(cr, box, radius)
    else: cairo_rectangle(cr, left, top, right - left, bottom - top)
    cairo_clip(cr)
    return true

unsafe fn browser_draw_clips(cr: ptr<char>, page: ptr<BrowserPage>, styles: ptr<BrowserStyle>, owner: i64, clips: ptr<WebOverflowClip>, overflow: i64, positions: ptr<WebScrollPosition>, transforms: ptr<WebTransform>, scroll_y: i64, math: ptr<WebMathView>) -> bool:
    let base: WebMatrix
    if transforms != (0 as ptr<WebTransform>): cairo_get_matrix(cr, &base)
    while owner > 0:
        let clip: BrowserRect = web_clip_rect(&styles[owner], browser_project_box(page, owner, positions, scroll_y), math)
        let transform: ptr<WebTransform> = 0 as ptr<WebTransform>
        if transforms != (0 as ptr<WebTransform>): transform = &transforms[owner]
        if not browser_draw_clip(cr, clip, 3, 0, transform): return false
        if transforms != (0 as ptr<WebTransform>): cairo_set_matrix(cr, &base)
        owner = styles[page.nodes[owner].parent].clip_owner
    while overflow > 0:
        let box: BrowserRect = browser_project_box(page, overflow, positions, scroll_y)
        let clip: BrowserRect = web_overflow_rect(&clips[overflow], box.x, box.y)
        let axes: i64 = clips[overflow].axes
        let radius: i64 = clips[overflow].radius
        let transform: ptr<WebTransform> = 0 as ptr<WebTransform>
        if transforms != (0 as ptr<WebTransform>): transform = &transforms[overflow]
        if not browser_draw_clip(cr, clip, axes, radius, transform): return false
        if transforms != (0 as ptr<WebTransform>): cairo_set_matrix(cr, &base)
        overflow = clips[overflow].parent
    let left: f64
    let top: f64
    let right: f64
    let bottom: f64
    cairo_clip_extents(cr, &left, &top, &right, &bottom)
    return left < right and top < bottom

unsafe fn browser_opacity_end(cr: ptr<char>, opacity: i64):
    # Do not retain a completed layer as the source of a subsequent group.
    cairo_pop_group_to_source(cr)
    cairo_paint_with_alpha(cr, (opacity as f64) / (WEB_OPAQUE as f64))
    cairo_restore(cr)

unsafe fn browser_draw_visual(cr: ptr<char>, metrics: ptr<WebMetrics>, page: ptr<BrowserPage>, view: BrowserRect, zoom: i64, paint: ptr<WebAnimationPaint>, positions: ptr<WebScrollPosition>, transforms: ptr<WebTransform>):
    let depth: i64 = page.storage.visual.opacity_depth
    if depth == 0 or depth * view.w * view.h * zoom * zoom <= 33554432:
        browser_draw_visual_band(cr, metrics, page, view, paint, positions, transforms)
        return
    # Bound simultaneous layer pixels to 128 MiB by replaying device-aligned bands.
    let band: i64 = max(1, 33554432 / (depth * max(1, view.w) * zoom * zoom))
    let y: i64 = 0
    while y < view.h:
        cairo_save(cr)
        cairo_rectangle(cr, 0.0, y as f64, view.w as f64, min(band, view.h - y) as f64)
        cairo_clip(cr)
        browser_draw_visual_band(cr, metrics, page, view, paint, positions, transforms)
        cairo_restore(cr)
        if cairo_status(cr) != 0: return
        y += band

unsafe fn browser_draw_visual_band(cr: ptr<char>, metrics: ptr<WebMetrics>, page: ptr<BrowserPage>, view: BrowserRect, paint: ptr<WebAnimationPaint>, positions: ptr<WebScrollPosition>, transforms: ptr<WebTransform>):
    let styles: ptr<BrowserStyle> = buffer_data(&page.storage.visual.styles)
    let generated: ptr<WebGenerated> = &page.storage.visual.generated
    let math: ptr<Buffer<WebMathNode>> = &page.storage.visual.math
    let math_view: WebMathView = WebMathView(buffer_data(math), buffer_len(math), page.layout_width, page.layout_height)
    let overflow_clips: ptr<WebOverflowClip> = browser_overflow_clips(page)
    let root: i64 = web_paint_root(page.source, page.nodes)
    let root_group: bool = root > 0 and not page.boxes[root].hidden and styles[root].display != WEB_BOXLESS and styles[root].opacity < WEB_OPAQUE
    if root_group:
        if styles[root].opacity == 0: return
        cairo_save(cr)
        cairo_push_group(cr)
    let canvas_node: i64 = browser_canvas_background(page, styles, paint)
    if canvas_node > 0:
        let rect: BrowserRect = browser_project_box(page, canvas_node, positions, view.y)
        rect.w = max(1, rect.w)
        rect.h = max(1, rect.h)
        let style: BrowserStyle = styles[canvas_node]
        if paint != (0 as ptr<WebAnimationPaint>): style.background = paint[canvas_node].background
        cairo_save(cr)
        if style.clip_owner == 0 or browser_draw_clips(cr, page, styles, style.clip_owner, overflow_clips, 0, positions, transforms, view.y, &math_view):
            browser_background(cr, &style, rect)
        cairo_restore(cr)
    let shadow_budget: i64 = 524288
    let cursor: WebPaintCursor = browser_page_paint_cursor(page, false)
    let viewport: BrowserRect = BrowserRect(0, 0, view.w, view.h)
    let clip: BrowserRect = viewport
    let clip_owner: i64 = 0
    let active_clip: i64 = 0
    let active_overflow: i64 = 0
    let clip_nonempty: bool = true
    let transparent: i64 = 0
    let depth: i64 = 0
    let opened: i64 = 0
    let default_offset: i64 = 0 - view.y
    while true:
        let entry: i64 = web_paint_next(&cursor)
        if entry == 0: break
        if transparent > 0:
            if entry == WEB_PAINT_GROUP_END - transparent: transparent = 0
            continue
        if entry < WEB_PAINT_GROUP_END:
            let node: i64 = WEB_PAINT_GROUP_END - entry
            if root_group and node == root: continue
            if opened == depth:
                if active_clip > 0 or active_overflow > 0: cairo_restore(cr)
                active_clip = 0
                active_overflow = 0
                clip_nonempty = true
                browser_opacity_end(cr, styles[node].opacity)
                opened -= 1
            depth -= 1
            continue
        let origin: i64 = entry
        let fragment: ptr<CssFlowFragment>
        if entry < 0:
            fragment = &page.fragments[-1 - entry]
            origin = fragment.node_index
        if page.boxes[origin].hidden: continue
        if entry > 0 and (page.nodes[origin].kind != HTML_ELEMENT or styles[origin].display == WEB_BOXLESS): continue
        if entry > 0 and styles[origin].opacity < WEB_OPAQUE and (not root_group or origin != root):
            if styles[origin].opacity == 0:
                transparent = origin
                continue
            depth += 1
        let owner: i64 = 0
        if transforms != (0 as ptr<WebTransform>): owner = transforms[origin].owner
        if owner < 0: continue
        if clip_owner != owner:
            clip_owner = owner
            clip = viewport
            if owner > 0: clip = browser_transform_clip(&transforms[owner], viewport)
        let rect: BrowserRect
        let top: i64 = 0
        let right: i64 = 0
        let visible: bool = false
        let pseudo: ptr<WebPseudo>
        let style: ptr<BrowserStyle> = &styles[origin]
        if entry > 0:
            if style.invisible: continue
            rect = browser_project_box(page, origin, positions, view.y)
            if rect.w <= 0 or rect.h <= 0: continue
            if style.shadow[0] == 0 and (rect.y >= clip.y + clip.h or rect.y + rect.h <= clip.y or rect.x >= clip.x + clip.w or rect.x + rect.w <= clip.x): continue
        else:
            top = fragment.y + default_offset
            if positions != (0 as ptr<WebScrollPosition>): top = fragment.y + positions[origin].origin
            right = min(clip.x + clip.w, fragment.clip_x + fragment.clip_width)
            visible = top < clip.y + clip.h and top + fragment.line_height > clip.y and fragment.x < right
            if fragment.pseudo == 0:
                if not visible or style.invisible: continue
            else:
                pseudo = web_pseudo_at(generated, origin, fragment.pseudo)
                if pseudo == (0 as ptr<WebPseudo>) or pseudo.style.invisible: continue
                if not visible and pseudo.style.shadow[0] == 0: continue
        # Groups with no visible draws need no surface; a descendant may still paint out of its box.
        if opened < depth:
            if active_clip > 0 or active_overflow > 0: cairo_restore(cr)
            active_clip = 0
            active_overflow = 0
            clip_nonempty = true
            while opened < depth:
                cairo_save(cr)
                cairo_push_group(cr)
                opened += 1
        let clipping: i64 = styles[origin].clip_owner
        let overflow: i64 = web_overflow_owner(overflow_clips, origin, entry < 0)
        if clipping != active_clip or overflow != active_overflow:
            if active_clip > 0 or active_overflow > 0: cairo_restore(cr)
            active_clip = clipping
            active_overflow = overflow
            clip_nonempty = true
            if active_clip > 0 or active_overflow > 0:
                cairo_save(cr)
                clip_nonempty = browser_draw_clips(cr, page, styles, clipping, overflow_clips, overflow, positions, transforms, view.y, &math_view)
        if not clip_nonempty: continue
        if entry > 0:
            if owner > 0:
                cairo_save(cr)
                cairo_transform(cr, &transforms[owner].matrix)
            if paint != (0 as ptr<WebAnimationPaint>) and (paint[origin].background != style.background or paint[origin].color != style.color):
                let sampled: BrowserStyle = style[0]
                sampled.background = paint[origin].background
                sampled.color = paint[origin].color
                browser_draw_visual_box(cr, &sampled, rect, clip, origin == canvas_node, &shadow_budget, &math_view)
            else: browser_draw_visual_box(cr, style, rect, clip, origin == canvas_node, &shadow_budget, &math_view)
            if owner > 0: cairo_restore(cr)
            continue
        if owner > 0:
            cairo_save(cr)
            cairo_transform(cr, &transforms[owner].matrix)
            if visible: pango_cairo_update_layout(cr, metrics.layout)
        if fragment.pseudo == 0:
            let color: i64 = fragment.color_rgb
            if paint != (0 as ptr<WebAnimationPaint>): color = paint[origin].color
            browser_draw_visual_run(cr, metrics, page, fragment, &styles[origin], top, right, clip, &math_view, color)
        else:
            let sampled: BrowserStyle = pseudo.style
            if paint != (0 as ptr<WebAnimationPaint>):
                if sampled.paint_color_inherited: sampled.color = paint[origin].color
                if sampled.paint_background_inherited: sampled.background = paint[origin].background
            if fragment.byte_length == 0 or sampled.display == WEB_INLINE:
                let left: i64 = max(fragment.clip_x, fragment.x)
                let end: i64 = min(fragment.clip_x + fragment.clip_width, fragment.x + fragment.advance)
                let piece: BrowserRect = BrowserRect(left, top, end - left, fragment.line_height)
                browser_draw_visual_box(cr, &sampled, piece, clip, false, &shadow_budget, &math_view)
            if fragment.byte_length > 0 and visible: browser_draw_visual_run(cr, metrics, page, fragment, &sampled, top, right, clip, &math_view, sampled.color)
        if owner > 0:
            cairo_restore(cr)
            if visible: pango_cairo_update_layout(cr, metrics.layout)
    if active_clip > 0 or active_overflow > 0: cairo_restore(cr)
    if root_group: browser_opacity_end(cr, styles[root].opacity)
