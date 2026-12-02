use browser_colors

const WEB_ANIMATION_BASE: i64 = 88
const WEB_ANIMATION_NAME: i64 = 0
const WEB_ANIMATION_DURATION: i64 = 1
const WEB_ANIMATION_DELAY: i64 = 2
const WEB_ANIMATION_ITERATIONS: i64 = 3
const WEB_ANIMATION_FILL: i64 = 4
const WEB_ANIMATION_TIMING: i64 = 5
const WEB_ANIMATION_FIELDS: i64 = 6
const WEB_ANIMATION_ALL: i64 = WEB_ANIMATION_BASE + WEB_ANIMATION_FIELDS
const WEB_ANIMATION_SCALE: i64 = 100000
const WEB_ANIMATION_BAD: i64 = -86400000001
const WEB_KEYFRAME_COLOR: i64 = 1
const WEB_KEYFRAME_BACKGROUND: i64 = 2

const WEB_TRANSITION_BASE: i64 = 152
const WEB_TRANSITION_PROPERTY: i64 = 0
const WEB_TRANSITION_DURATION: i64 = 1
const WEB_TRANSITION_DELAY: i64 = 2
const WEB_TRANSITION_TIMING: i64 = 3
const WEB_TRANSITION_FIELDS: i64 = 4
const WEB_TRANSITION_ALL: i64 = WEB_TRANSITION_BASE + WEB_TRANSITION_FIELDS
const WEB_TRANSITION_NONE: i64 = 3
const WEB_TRANSITION_IGNORED: i64 = 4
const WEB_TRANSITION_LIMIT: i64 = 512
const WEB_ANIMATION_MAX_ELAPSED: i64 = 9000000000000000

struct WebTransition:
    node: i64
    property: i64
    changed: i64
    duration: i64
    delay: i64
    timing: i64
    source: i64
    target: i64
    reversing_start: i64
    shortening: i64

struct WebAnimationStop:
    offset: i64
    color: i64
    background: i64

struct WebKeyframes:
    name_start: i64
    name_length: i64
    bounds: CssMediaRange
    layer: i64
    properties: i64
    count: i64
    stops: [32]WebAnimationStop

struct WebAnimationNames:
    source: ptr<char>
    keyframes: ptr<WebKeyframes>
    count: i64
    width: i64
    height: i64
    ranks: ptr<i64>

unsafe fn web_animation_ident(p: ptr<char>, start: i64, end: i64) -> bool:
    if end - start > 64 or not css_ident_start(p, start, end): return false
    for i in start..end:
        if not css_ident_byte(p[i]): return false
    let s: string = p as string
    let n: i64 = end - start
    return not (css_range_equal(s, start, n, "none") or css_range_equal(s, start, n, "initial") or css_range_equal(s, start, n, "inherit") or css_range_equal(s, start, n, "unset") or css_range_equal(s, start, n, "revert") or css_range_equal(s, start, n, "revert-layer") or css_range_equal(s, start, n, "default"))

# Fixed-point thousandths, rejecting out-of-budget magnitudes rather than clamping.
unsafe fn web_animation_number(p: ptr<char>, at: ptr<i64>, end: i64) -> i64:
    let i: i64 = at[0]
    let negative: bool = i < end and p[i] == '-'
    if i < end and (p[i] == '+' or negative): i += 1
    let first: i64 = i
    let whole: i64 = 0
    while i < end and p[i] >= '0' and p[i] <= '9':
        whole = whole * 10 + (p[i] as i64 - 48)
        if whole > 86400000: return WEB_ANIMATION_BAD
        i += 1
    let digits: i64 = i - first
    let value: i64 = whole * 1000
    if i + 1 < end and p[i] == '.' and p[i + 1] >= '0' and p[i + 1] <= '9':
        i += 1
        let place: i64 = 100
        while i < end and p[i] >= '0' and p[i] <= '9':
            if place == 0 and p[i] != '0': return WEB_ANIMATION_BAD
            value += (p[i] as i64 - 48) * place
            place /= 10
            digits += 1
            i += 1
    if digits == 0 or value > 86400000000: return WEB_ANIMATION_BAD
    at[0] = i
    if negative: return 0 - value
    return value

unsafe fn web_animation_value(p: ptr<char>, start: i64, end: i64, field: i64) -> i64:
    let s: string = p as string
    let n: i64 = end - start
    if field == WEB_ANIMATION_NAME:
        if css_range_equal(s, start, n, "none"): return 0
        if web_animation_ident(p, start, end): return (start + 1) * 128 + n
    elif field == WEB_ANIMATION_DURATION or field == WEB_ANIMATION_DELAY:
        let at: i64 = start
        let number: i64 = web_animation_number(p, &at, end)
        if number == WEB_ANIMATION_BAD or (field == WEB_ANIMATION_DURATION and number < 0): return WEB_ANIMATION_BAD
        if css_range_equal(s, at, end - at, "ms"): return number
        if abs(number) <= 86400000 and css_range_equal(s, at, end - at, "s"): return number * 1000
    elif field == WEB_ANIMATION_ITERATIONS:
        if css_range_equal(s, start, n, "infinite"): return -1
        let at: i64 = start
        let count: i64 = web_animation_number(p, &at, end)
        if at == end and count >= 0 and count <= 1000000: return count
    elif field == WEB_ANIMATION_FILL:
        if css_range_equal(s, start, n, "none"): return 0
        if css_range_equal(s, start, n, "forwards"): return 1
        if css_range_equal(s, start, n, "backwards"): return 2
        if css_range_equal(s, start, n, "both"): return 3
    elif field == WEB_ANIMATION_TIMING:
        if css_range_equal(s, start, n, "ease"): return 0
        if css_range_equal(s, start, n, "linear"): return 1
        if css_range_equal(s, start, n, "ease-in"): return 2
        if css_range_equal(s, start, n, "ease-out"): return 3
        if css_range_equal(s, start, n, "ease-in-out"): return 4
    return WEB_ANIMATION_BAD

# shortcut: one unquoted animation name; no lists, direction, play state, or custom timing functions.
unsafe fn web_animation_shorthand(p: ptr<char>, start: i64, end: i64, values: ptr<i64>) -> bool:
    values[WEB_ANIMATION_ITERATIONS] = 1000
    let seen: i64 = 0
    let at: i64 = css_trivia(p, start, end)
    if at < 0: return false
    while at < end:
        let stop: i64 = at
        while stop < end and not css_space(p[stop]) and p[stop] != '/': stop += 1
        let field: i64 = WEB_ANIMATION_DURATION
        if (seen & (1 << field)) != 0: field = WEB_ANIMATION_DELAY
        let value: i64 = web_animation_value(p, at, stop, field)
        if value == WEB_ANIMATION_BAD:
            field = WEB_ANIMATION_ITERATIONS
            value = web_animation_value(p, at, stop, field)
        if value == WEB_ANIMATION_BAD:
            field = WEB_ANIMATION_TIMING
            value = web_animation_value(p, at, stop, field)
        if value == WEB_ANIMATION_BAD:
            field = WEB_ANIMATION_FILL
            value = web_animation_value(p, at, stop, field)
        if value == WEB_ANIMATION_BAD:
            let s: string = p as string
            let n: i64 = stop - at
            if css_range_equal(s, at, n, "normal") or css_range_equal(s, at, n, "reverse") or css_range_equal(s, at, n, "alternate") or css_range_equal(s, at, n, "alternate-reverse") or css_range_equal(s, at, n, "running") or css_range_equal(s, at, n, "paused") or css_range_equal(s, at, n, "step-start") or css_range_equal(s, at, n, "step-end"): return false
            field = WEB_ANIMATION_NAME
            value = web_animation_value(p, at, stop, field)
        if value == WEB_ANIMATION_BAD or (seen & (1 << field)) != 0: return false
        values[field] = value
        seen |= 1 << field
        at = css_trivia(p, stop, end)
        if at <= stop and stop < end: return false
    return seen != 0

unsafe fn web_transition_value(p: ptr<char>, start: i64, end: i64, field: i64) -> i64:
    if field == WEB_TRANSITION_DURATION: return web_animation_value(p, start, end, WEB_ANIMATION_DURATION)
    if field == WEB_TRANSITION_DELAY: return web_animation_value(p, start, end, WEB_ANIMATION_DELAY)
    if field == WEB_TRANSITION_TIMING: return web_animation_value(p, start, end, WEB_ANIMATION_TIMING)
    let source: string = p as string
    let length: i64 = end - start
    if css_range_equal(source, start, length, "all"): return 0
    if css_range_equal(source, start, length, "color"): return WEB_KEYFRAME_COLOR
    if css_range_equal(source, start, length, "background-color") or css_range_equal(source, start, length, "background"): return WEB_KEYFRAME_BACKGROUND
    if css_range_equal(source, start, length, "none"): return WEB_TRANSITION_NONE
    if web_animation_ident(p, start, end): return WEB_TRANSITION_IGNORED
    return WEB_ANIMATION_BAD

unsafe fn web_transition_item(p: ptr<char>, at: i64, end: i64, values: ptr<i64>) -> bool:
    let seen: i64 = 0
    for field in 0..WEB_TRANSITION_FIELDS: values[field] = 0
    while at < end:
        let stop: i64 = at
        while stop < end and not css_space(p[stop]) and p[stop] != '/': stop += 1
        let field: i64 = WEB_TRANSITION_DURATION
        if (seen & (1 << field)) != 0: field = WEB_TRANSITION_DELAY
        let value: i64 = web_transition_value(p, at, stop, field)
        if value == WEB_ANIMATION_BAD:
            field = WEB_TRANSITION_TIMING
            value = web_transition_value(p, at, stop, field)
        if value == WEB_ANIMATION_BAD:
            let source: string = p as string
            let length: i64 = stop - at
            if css_range_equal(source, at, length, "step-start") or css_range_equal(source, at, length, "step-end") or css_range_equal(source, at, length, "normal") or css_range_equal(source, at, length, "allow-discrete"): return false
            field = WEB_TRANSITION_PROPERTY
            value = web_transition_value(p, at, stop, field)
        if value == WEB_ANIMATION_BAD or (seen & (1 << field)) != 0: return false
        values[field] = value
        seen |= 1 << field
        at = css_trivia(p, stop, end)
        if at <= stop and stop < end: return false
    return seen != 0

# shortcut: at most two items per list; extend the cascade slots for longer lists.
unsafe fn web_transition_parse(p: ptr<char>, start: i64, end: i64, field: i64, values: ptr<i64>) -> bool:
    let shorthand: bool = field == WEB_TRANSITION_FIELDS
    let property: bool = shorthand or field == WEB_TRANSITION_PROPERTY
    for item in 0..2:
        let left: i64 = css_trivia(p, start, end)
        let comma: i64 = left
        if left < 0 or css_find_delimiter(p, &comma, end, ',', ',') < 0: return false
        let right: i64 = css_value_end(p, left, comma)
        if left >= right: return false
        let slot: i64 = item
        if shorthand:
            slot *= WEB_TRANSITION_FIELDS
            if not web_transition_item(p, left, right, values + slot): return false
        else:
            values[slot] = web_transition_value(p, left, right, field)
            if values[slot] == WEB_ANIMATION_BAD: return false
        if property and values[slot] == WEB_TRANSITION_NONE and (item != 0 or comma != end): return false
        if comma == end:
            if item == 0:
                # Timing lists repeat; a missing property item cannot match anything.
                if shorthand:
                    for part in 0..WEB_TRANSITION_FIELDS: values[WEB_TRANSITION_FIELDS + part] = values[part]
                    values[WEB_TRANSITION_FIELDS + WEB_TRANSITION_PROPERTY] = WEB_TRANSITION_IGNORED
                elif property: values[1] = WEB_TRANSITION_IGNORED
                else: values[1] = values[0]
            return true
        start = comma + 1
    return false

# Bind now: inline and var() expansion buffers are temporary. Names are case-sensitive.
unsafe fn web_animation_name(names: ptr<WebAnimationNames>, source: string, token: i64) -> i64:
    # Table indices and CSS-wide values are below the packed source-token range.
    if token < 128: return token
    let length: i64 = token % 128
    let name: ptr<char> = (source as ptr<char>) + token / 128 - 1
    let i: i64 = names.count
    let winner: i64 = 0
    let best: i64 = -1
    while i > 0:
        let frame: ptr<WebKeyframes> = &names.keyframes[i - 1]
        let rank: i64 = CSS_LAYER_LIMIT + 1
        if frame.layer > 0: rank = names.ranks[frame.layer]
        if rank > 0 and rank > best and css_media_matches(frame.bounds, names.width, names.height) and frame.name_length == length and css_bytes_equal(name, names.source + frame.name_start, length, false):
            if frame.layer == 0: return i
            winner = i
            best = rank
        i -= 1
    return winner

unsafe fn web_keyframe_offset(p: ptr<char>, start: i64, end: i64) -> i64:
    if css_range_equal(p as string, start, end - start, "from"): return 0
    if css_range_equal(p as string, start, end - start, "to"): return WEB_ANIMATION_SCALE
    let at: i64 = start
    let offset: i64 = web_animation_number(p, &at, end)
    if offset >= 0 and offset <= WEB_ANIMATION_SCALE and at == end - 1 and p[at] == '%': return offset
    return -1

unsafe fn web_keyframe_insert(frame: ptr<WebKeyframes>, offset: i64, color: i64, background: i64) -> bool:
    let i: i64 = 0
    while i < frame.count and frame.stops[i].offset < offset: i += 1
    if i == frame.count or frame.stops[i].offset != offset:
        if frame.count == 32: return false
        let j: i64 = frame.count
        while j > i:
            frame.stops[j] = frame.stops[j - 1]
            j -= 1
        frame.stops[i] = WebAnimationStop(offset, -2, -2)
        frame.count += 1
    if color != -2:
        frame.stops[i].color = color
        frame.properties |= WEB_KEYFRAME_COLOR
    if background != -2:
        frame.stops[i].background = background
        frame.properties |= WEB_KEYFRAME_BACKGROUND
    return true

unsafe fn web_keyframes_read(p: ptr<char>, range: ptr<CssKeyframesRange>, output: ptr<Buffer<WebKeyframes>>) -> i64:
    let start: i64 = css_trivia(p, range.name_start, range.opening)
    if start < 0: return 0
    let end: i64 = start
    while end < range.opening and css_ident_byte(p[end]): end += 1
    if not web_animation_ident(p, start, end) or css_trivia(p, end, range.opening) != range.opening: return 0
    let frame: WebKeyframes
    frame.name_start = start
    frame.name_length = end - start
    frame.bounds = range.bounds
    frame.layer = range.layer
    let at: i64 = range.opening + 1
    while at < range.close:
        at = css_trivia(p, at, range.close)
        if at < 0 or at == range.close: break
        let selector: i64 = at
        # A malformed semicolon rule must not swallow the following valid frame.
        let opening: i64 = css_find_delimiter(p, &at, range.close, '{', ';')
        if opening < 0 or opening == range.close: break
        at = opening + 1
        if p[opening] == ';': continue
        let close: i64 = css_find_delimiter(p, &at, range.close, '}', '}')
        if close < 0 or close == range.close: break
        at = close + 1
        let offsets: [32]i64
        let count: i64 = 0
        let i: i64 = selector
        while i <= opening:
            let left: i64 = css_trivia(p, i, opening)
            let comma: i64 = left
            if comma < 0 or css_find_delimiter(p, &comma, opening, ',', ',') < 0:
                count = 0
                break
            let offset: i64 = web_keyframe_offset(p, left, css_value_end(p, left, comma))
            if offset < 0 or count == 32:
                count = 0
                break
            offsets[count] = offset
            count += 1
            i = comma + 1
        if count == 0: continue
        let color: i64 = -2
        let background: i64 = -2
        i = opening + 1
        while i < close:
            i = css_trivia(p, i, close)
            if i < 0 or i == close: break
            let declaration: CssDeclaration
            let status: i64 = css_read_declaration(p, &i, close, &declaration)
            if status < 0: break
            if status != 0 or declaration.important: continue
            let source: string = p as string
            let ink: bool = css_property_equal(source, &declaration, "color")
            let shorthand: bool = css_property_equal(source, &declaration, "background")
            if not ink and not shorthand and not css_property_equal(source, &declaration, "background-color"): continue
            let value: i64 = web_color(source, &declaration)
            if shorthand and css_value_equal(source, &declaration, "none"): value = -1
            if value != -2:
                if ink: color = value
                else: background = value
        if color == -2 and background == -2: continue
        for j in 0..count:
            # shortcut: discard an over-budget definition instead of keeping a truncated timeline.
            if not web_keyframe_insert(&frame, offsets[j], color, background): return 0
    return buffer_push(output, frame)

unsafe fn web_animation_progress(animation: ptr<i64>, elapsed: i64, next: ptr<i64>) -> i64:
    let duration: i64 = animation[WEB_ANIMATION_DURATION]
    let delay: i64 = animation[WEB_ANIMATION_DELAY]
    let count: i64 = animation[WEB_ANIMATION_ITERATIONS]
    let fill: i64 = animation[WEB_ANIMATION_FILL]
    elapsed = max(0, min(elapsed, WEB_ANIMATION_MAX_ELAPSED))
    let active: i64 = elapsed * 1000 - delay
    let until: i64 = duration * max(0, count) / 1000
    let wake: i64 = 0
    let progress: i64 = -1
    if active < 0:
        wake = (delay + 999) / 1000
        if (fill & 2) != 0: progress = 0
    elif duration == 0 or (count >= 0 and active >= until):
        if (fill & 1) != 0:
            progress = 0
            if count < 0: progress = WEB_ANIMATION_SCALE
            elif count > 0:
                progress = (count % 1000) * 100
                if progress == 0: progress = WEB_ANIMATION_SCALE
    else:
        wake = elapsed + 16
        if count >= 0: wake = min(wake, (delay + until + 999) / 1000)
        progress = (active % duration) * WEB_ANIMATION_SCALE / duration
    if wake > elapsed and (next[0] == 0 or wake < next[0]): next[0] = wake
    return progress

fn web_animation_curve(t: f64, first: f64, second: f64) -> f64:
    let rest: f64 = 1.0 - t
    return 3.0 * rest * t * (rest * first + t * second) + t * t * t

fn web_animation_ease(progress: i64, timing: i64) -> i64:
    if timing == 1 or progress == 0 or progress == WEB_ANIMATION_SCALE: return progress
    let x1: f64 = 0.25
    let x2: f64 = 0.25
    let y1: f64 = 0.1
    if timing == 2 or timing == 4: x1 = 0.42
    elif timing == 3: x1 = 0.0
    if timing == 2: x2 = 1.0
    elif timing == 3 or timing == 4: x2 = 0.58
    if timing != 0: y1 = 0.0
    let x: f64 = (progress as f64) / (WEB_ANIMATION_SCALE as f64)
    let left: f64 = 0.0
    let right: f64 = 1.0
    for i in 0..16:
        let t: f64 = (left + right) / 2.0
        if web_animation_curve(t, x1, x2) < x: left = t
        else: right = t
    return (web_animation_curve((left + right) / 2.0, y1, 1.0) * (WEB_ANIMATION_SCALE as f64) + 0.5) as i64

fn web_animation_mix(a: i64, b: i64, progress: i64) -> i64:
    let left: i64 = (WEB_ANIMATION_SCALE - progress) * web_alpha(a)
    let right: i64 = progress * web_alpha(b)
    let sum: i64 = left + right
    if sum == 0: return -1
    let rgb: i64 = 0
    for i in 0..3:
        let shift: i64 = i * 8
        let channel: i64 = (((a >> shift) & 255) * left + ((b >> shift) & 255) * right + sum / 2) / sum
        rgb |= channel << shift
    return web_pack_color(rgb, (sum + WEB_ANIMATION_SCALE / 2) / WEB_ANIMATION_SCALE)

unsafe fn web_transition_options(values: ptr<i64>, property: i64) -> i64:
    let slot: i64 = WEB_TRANSITION_FIELDS
    while slot >= 0:
        let match_property: i64 = values[slot + WEB_TRANSITION_PROPERTY]
        if match_property == 0 or match_property == (1 << property): return slot
        slot -= WEB_TRANSITION_FIELDS
    return -1

fn web_transition_end(effect: WebTransition) -> i64:
    return effect.changed + (effect.delay + effect.duration + 999) / 1000

unsafe fn web_transition_progress(effect: WebTransition, elapsed: i64, next: ptr<i64>) -> i64:
    let end: i64 = web_transition_end(effect)
    if elapsed < effect.changed or elapsed >= end: return -1
    let active: i64 = (elapsed - effect.changed) * 1000 - effect.delay
    let wake: i64 = min(elapsed + 16, end)
    if active < 0: wake = effect.changed + (effect.delay + 999) / 1000
    if next != (0 as ptr<i64>) and (next[0] == 0 or wake < next[0]): next[0] = wake
    if active <= 0: return 0
    return web_animation_ease(active * WEB_ANIMATION_SCALE / effect.duration, effect.timing)

unsafe fn web_transition_update(effect: ptr<WebTransition>, from: i64, target: i64, options: ptr<i64>, elapsed: i64) -> bool:
    let previous: WebTransition = effect[0]
    let progress: i64 = -1
    if previous.node != 0: progress = web_transition_progress(previous, elapsed, 0 as ptr<i64>)
    if progress >= 0:
        if previous.target == target: return true
        from = web_animation_mix(previous.source, previous.target, progress)
    let duration: i64 = options[WEB_TRANSITION_DURATION]
    let delay: i64 = options[WEB_TRANSITION_DELAY]
    if from == target or duration + delay <= 0: return false
    let scale: i64 = WEB_ANIMATION_SCALE
    let reversing_start: i64 = from
    if progress >= 0 and target == previous.reversing_start:
        # A reversal only travels the remaining fraction; positive delays are not shortened.
        scale = WEB_ANIMATION_SCALE - previous.shortening + progress * previous.shortening / WEB_ANIMATION_SCALE
        reversing_start = previous.target
        duration = duration * scale / WEB_ANIMATION_SCALE
        if delay < 0: delay = delay * scale / WEB_ANIMATION_SCALE
    if duration + delay <= 0: return false
    effect[0] = WebTransition(0, 0, elapsed, duration, delay, options[WEB_TRANSITION_TIMING], from, target, reversing_start, scale)
    return true

unsafe fn web_animation_color(frame: ptr<WebKeyframes>, progress: i64, timing: i64, base: i64, background: bool) -> i64:
    let left: i64 = 0
    let right: i64 = WEB_ANIMATION_SCALE
    let a: i64 = base
    let b: i64 = base
    for i in 0..frame.count:
        let stop: ptr<WebAnimationStop> = &frame.stops[i]
        let value: i64 = stop.color
        if background: value = stop.background
        if value == -2: continue
        if stop.offset == progress: return value
        if stop.offset < progress:
            left = stop.offset
            a = value
        else:
            right = stop.offset
            b = value
            break
    if a == b: return a
    let segment: i64 = (progress - left) * WEB_ANIMATION_SCALE / (right - left)
    return web_animation_mix(a, b, web_animation_ease(segment, timing))
