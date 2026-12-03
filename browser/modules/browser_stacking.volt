use browser_styles

unsafe fn web_transform_affects_box(style: ptr<BrowserStyle>, box: ptr<CssLayoutBox>) -> bool:
    # Ordinary non-replaced inlines don't generate transformable boxes.
    return style.display != WEB_BOXLESS and style.transform.list != 0 and not box.hidden and (style.display != WEB_INLINE or web_out_of_flow(style.position) or box.width > 0 or box.height > 0)

unsafe fn web_box_parent(nodes: ptr<HtmlNode>, styles: ptr<BrowserStyle>, node: i64) -> i64:
    let parent: i64 = nodes[node].parent
    while parent > 0 and styles[parent].display == WEB_BOXLESS: parent = nodes[parent].parent
    return parent

unsafe fn web_containment_applies(out: ptr<CssLayoutContext>, styles: ptr<BrowserStyle>, node: i64, flags: i64) -> bool:
    let style: ptr<BrowserStyle> = &styles[node]
    if (style.containment & flags) == 0 or style.display == 0 or style.display == WEB_BOXLESS or style.display == WEB_TABLE_ROW or web_table_group(style.display) or out.nodes[node].kind != HTML_ELEMENT: return false
    let parent: i64 = web_box_parent(out.nodes, styles, node)
    let outer: i64 = styles[parent].display
    return style.display != WEB_INLINE or web_out_of_flow(style.position) or outer == WEB_FLEX or outer == WEB_GRID

unsafe fn web_starts_context(out: ptr<CssLayoutContext>, styles: ptr<BrowserStyle>, node: i64) -> bool:
    let style: ptr<BrowserStyle> = &styles[node]
    if style.display == WEB_BOXLESS: return false
    return style.opacity < WEB_OPAQUE or style.position == WEB_POSITION_FIXED or style.position == WEB_POSITION_STICKY or (style.position != WEB_POSITION_STATIC and style.z_index != WEB_Z_AUTO) or web_transform_affects_box(style, &out.boxes[node]) or web_containment_applies(out, styles, node, WEB_CONTAIN_LAYOUT | WEB_CONTAIN_PAINT)

# Group ends live below every possible one-based fragment index.
const WEB_PAINT_GROUP_END: i64 = 0 - CSS_FRAGMENT_LIMIT - 1

unsafe fn web_paint_root(source: string, nodes: ptr<HtmlNode>) -> i64:
    let root: i64 = nodes[0].first_child
    while root > 0 and not html_name_equal(source, &nodes[root], "html"): root = nodes[root].next_sibling
    return root

struct WebPaintCursor:
    fragments: ptr<CssFlowFragment>
    nodes: i64
    runs: i64
    order: ptr<i32>
    count: i64
    at: i64
    node: i64
    run: i64
    step: i64

unsafe fn web_paint_cursor(fragments: ptr<CssFlowFragment>, nodes: i64, runs: i64, order: ptr<i32>, count: i64, reverse: bool) -> WebPaintCursor:
    if reverse: return WebPaintCursor(fragments, nodes, runs, order, count, count - 1, nodes - 1, runs - 1, -1)
    return WebPaintCursor(fragments, nodes, runs, order, count, 0, 1, 0, 1)

unsafe fn web_paint_next(cursor: ptr<WebPaintCursor>) -> i64:
    if cursor.count > 0:
        if cursor.at < 0 or cursor.at >= cursor.count: return 0
        let entry: i64 = cursor.order[cursor.at] as i64
        cursor.at += cursor.step
        return entry
    let node: i64 = cursor.node
    let run: i64 = cursor.run
    if cursor.step > 0:
        if run < cursor.runs and (node >= cursor.nodes or css_fragment_paint_node(&cursor.fragments[run]) < node):
            cursor.run += 1
            return -1 - run
        if node >= cursor.nodes: return 0
    else:
        if node <= 0 or (run >= 0 and css_fragment_paint_node(&cursor.fragments[run]) >= node):
            if run < 0: return 0
            cursor.run -= 1
            return -1 - run
    cursor.node += cursor.step
    return node

struct WebStackList:
    first: i64
    last: i64

struct WebStackScope:
    owner: i64  # Nearest context, or the element itself if it starts one.
    layered: bool  # The implicit root retains the same order as the DOM fast path.
    above: bool
    flow: WebStackList
    positioned: WebStackList
    negative: i64
    positive: i64

struct WebStackLink:
    entry: i32
    next: i32

struct WebStackChild:
    parent: i64
    level: i64
    node: i64

struct WebStackPlan:
    scopes: ptr<WebStackScope>
    links: ptr<WebStackLink>
    children: ptr<WebStackChild>
    child_count: i64
    order: ptr<i32>
    used: i64
    styles: ptr<BrowserStyle>
    opacity_depth: i64

unsafe fn web_stack_compare(a: ptr<char>, b: ptr<char>) -> i32:
    let left: ptr<WebStackChild> = a as ptr<WebStackChild>
    let right: ptr<WebStackChild> = b as ptr<WebStackChild>
    if left.parent < right.parent: return -1
    if left.parent > right.parent: return 1
    if left.level < right.level: return -1
    if left.level > right.level: return 1
    if left.node < right.node: return -1
    if left.node > right.node: return 1
    return 0

# shortcut: preserve the root's ordinary DOM order, except for fixed/sticky overlays and signed levels.
unsafe fn web_emit_context(plan: ptr<WebStackPlan>, node: i64, depth: i64):
    let translucent: bool = node > 0 and plan.styles[node].opacity < WEB_OPAQUE
    if translucent and plan.styles[node].opacity > 0:
        depth += 1
        plan.opacity_depth = max(plan.opacity_depth, depth)
    if node > 0:
        plan.order[plan.used] = node as i32
        plan.used += 1
    let scope: ptr<WebStackScope> = &plan.scopes[node]
    let child: i64 = scope.negative
    while child > 0 and child <= plan.child_count:
        let item: ptr<WebStackChild> = &plan.children[child - 1]
        if item.parent != node or item.level >= 0: break
        web_emit_context(plan, item.node, depth)
        child += 1
    for phase in 0..2:
        let at: i64 = scope.flow.first
        if phase == 1: at = scope.positioned.first
        while at > 0:
            let item: WebStackLink = plan.links[at - 1]
            let entry: i64 = item.entry as i64
            if entry > 0 and plan.scopes[entry].owner == entry: web_emit_context(plan, entry, depth)
            else:
                plan.order[plan.used] = item.entry
                plan.used += 1
            at = item.next as i64
    child = scope.positive
    while child > 0 and child <= plan.child_count:
        let item: ptr<WebStackChild> = &plan.children[child - 1]
        if item.parent != node: break
        web_emit_context(plan, item.node, depth)
        child += 1
    if translucent:
        plan.order[plan.used] = (WEB_PAINT_GROUP_END - node) as i32
        plan.used += 1

# Paint-order entries are positive box nodes or negative one-based fragment indices.
unsafe fn web_build_paint_order(out: ptr<CssLayoutContext>, styles: ptr<BrowserStyle>, order: ptr<Buffer<i32>>, transfer: ptr<HttpTransfer>) -> i64:
    order.storage.len = 0
    let scopes: Buffer<WebStackScope>
    let links: Buffer<WebStackLink>
    let children: Buffer<WebStackChild>
    defer buffer_free(&scopes)
    defer buffer_free(&links)
    defer buffer_free(&children)
    # Layout bounds both counts, and the tree depth bounds recursion during emission.
    let capacity: i64 = out.node_count + out.fragment_count
    let groups: i64 = 0
    for node in 1..out.node_count:
        if styles[node].display != WEB_BOXLESS and not out.boxes[node].hidden and out.nodes[node].kind == HTML_ELEMENT and styles[node].opacity < WEB_OPAQUE: groups += 1
    if buffer_reserve(&scopes, out.node_count) < 0 or buffer_reserve(&links, capacity) < 0 or buffer_reserve(order, capacity + groups) < 0: return -12
    let scope: ptr<WebStackScope> = buffer_data(&scopes)
    let items: ptr<WebStackLink> = buffer_data(&links)
    let root: i64 = web_paint_root(out.html_source, out.nodes)
    let cursor: WebPaintCursor = web_paint_cursor(out.fragments, out.node_count, out.fragment_count, 0 as ptr<i32>, 0, false)
    let visited: i64 = 0
    let used: i64 = 0
    while true:
        let entry: i64 = web_paint_next(&cursor)
        if entry == 0: break
        if transfer != (0 as ptr<HttpTransfer>) and visited % 256 == 0:
            let remaining: i64 = http_transfer_remaining(transfer)
            if remaining < 0: return remaining
        visited += 1
        let node: i64 = entry
        # A ::after run is ordered after descendants but belongs to its originating element.
        if entry < 0: node = out.fragments[-1 - entry].node_index
        let owner: i64 = scope[node].owner
        let above: bool = scope[node].above
        if entry > 0:
            let parent: i64 = out.nodes[node].parent
            owner = scope[parent].owner
            above = scope[parent].above
            scope[node].owner = owner
            scope[node].above = above
            if out.boxes[node].hidden or out.nodes[node].kind != HTML_ELEMENT: continue
            let style: ptr<BrowserStyle> = &styles[node]
            if style.display == WEB_BOXLESS: continue
            let explicit: bool = web_starts_context(out, styles, node)
            if node == root or explicit:
                scope[node].owner = node
                scope[node].layered = explicit
                scope[node].above = false
                # The root's own background precedes negative layers. Auto and static contexts use level zero.
                if node != root and style.position != WEB_POSITION_STATIC and style.z_index != WEB_Z_AUTO and style.z_index != 0:
                    let status: i64 = buffer_push(&children, WebStackChild(owner, style.z_index, node))
                    if status < 0: return status
                    continue
                above = scope[owner].layered or style.position == WEB_POSITION_FIXED or style.position == WEB_POSITION_STICKY
                # Opacity contexts and positioned auto/zero boxes share a DOM-ordered phase.
                if groups > 0 and node != root: above = true
            elif (scope[owner].layered or groups > 0) and style.position != WEB_POSITION_STATIC:
                above = true
                scope[node].above = true
        elif out.boxes[node].hidden: continue
        let list: ptr<WebStackList> = &scope[owner].flow
        if above: list = &scope[owner].positioned
        items[used] = WebStackLink(entry as i32, 0 as i32)
        used += 1
        if list.last > 0: items[list.last - 1].next = used as i32
        else: list.first = used
        list.last = used
    let sorted: ptr<WebStackChild> = buffer_data(&children)
    let count: i64 = buffer_len(&children)
    if count > 1: qsort(sorted as ptr<char>, count as u64, sizeof(WebStackChild) as u64, callback(web_stack_compare))
    for i in 0..count:
        let parent: i64 = sorted[i].parent
        if sorted[i].level < 0:
            if scope[parent].negative == 0: scope[parent].negative = i + 1
        elif scope[parent].positive == 0: scope[parent].positive = i + 1
    let plan: WebStackPlan = WebStackPlan(scope, items, sorted, count, buffer_data(order), 0, styles, 0)
    web_emit_context(&plan, 0, 0)
    if transfer != (0 as ptr<HttpTransfer>):
        let remaining: i64 = http_transfer_remaining(transfer)
        if remaining < 0: return remaining
    order.storage.len = plan.used * sizeof(i32)
    return plan.opacity_depth
