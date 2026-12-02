use html
use buffer

link "-lexpat"
unsafe extern fn XML_ParserCreateNS(encoding: ptr<char>, separator: u8) -> ptr<char>
unsafe extern fn XML_ParserFree(parser: ptr<char>)
unsafe extern fn XML_SetUserData(parser: ptr<char>, data: ptr<char>)
unsafe extern fn XML_SetElementHandler(parser: ptr<char>, start: fnptr<(ptr<char>, ptr<char>, ptr<ptr<char>>)>, stop: fnptr<(ptr<char>, ptr<char>)>)
unsafe extern fn XML_SetCharacterDataHandler(parser: ptr<char>, text: fnptr<(ptr<char>, ptr<char>, i32)>)
unsafe extern fn XML_SetStartDoctypeDeclHandler(parser: ptr<char>, doctype: fnptr<(ptr<char>, ptr<char>, ptr<char>, ptr<char>, i32)>)
unsafe extern fn XML_SetSkippedEntityHandler(parser: ptr<char>, entity: fnptr<(ptr<char>, ptr<char>, i32)>)
unsafe extern fn XML_SetDefaultHandler(parser: ptr<char>, raw: fnptr<(ptr<char>, ptr<char>, i32)>)
unsafe extern fn XML_DefaultCurrent(parser: ptr<char>)
unsafe extern fn XML_Parse(parser: ptr<char>, text: ptr<char>, size: i32, final: i32) -> i32
unsafe extern fn XML_StopParser(parser: ptr<char>, resume: u8) -> i32

struct BrowserXhtmlTree:
    parser: ptr<char>
    nodes: ptr<Buffer<HtmlNode>>
    attrs: ptr<Buffer<HtmlAttribute>>
    bytes: ByteBuffer
    parent: i64
    depth: i64
    status: i64
    checking_tag: bool
    entity_length: i64
    entity: [6]char

unsafe fn xhtml_abort(tree: ptr<BrowserXhtmlTree>, status: i64):
    tree.status = status
    XML_StopParser(tree.parser, 0 as u8)

unsafe fn xhtml_append(tree: ptr<BrowserXhtmlTree>, text: ptr<char>, length: i64) -> i64:
    let start: i64 = tree.bytes.len
    if length > HTML_DOCUMENT_LIMIT - start: return -7
    if bytes_reserve(&tree.bytes, start + length) < 0: return -12
    for i in 0..length: tree.bytes.data[start + i] = text[i] as u8
    tree.bytes.len += length
    return start

unsafe fn xhtml_child(tree: ptr<BrowserXhtmlTree>, item: HtmlNode) -> i64:
    let index: i64 = buffer_len(tree.nodes)
    if index == HTML_NODE_LIMIT: return -7
    let status: i64 = buffer_push(tree.nodes, item)
    if status < 0: return status
    let nodes: ptr<HtmlNode> = buffer_data(tree.nodes)
    let parent: ptr<HtmlNode> = &nodes[tree.parent]
    let previous: i64 = parent.last_child
    if previous < 0: parent.first_child = index
    else:
        nodes[previous].next_sibling = index
        if nodes[previous].kind != HTML_ELEMENT: previous = nodes[previous].previous_element
    parent.last_child = index
    nodes[index].previous_element = previous
    return index

unsafe fn xhtml_start(data: ptr<char>, name: ptr<char>, attrs: ptr<ptr<char>>):
    let tree: ptr<BrowserXhtmlTree> = data as ptr<BrowserXhtmlTree>
    if tree.status < 0: return
    tree.checking_tag = true
    tree.entity_length = 0
    XML_DefaultCurrent(tree.parser)
    tree.checking_tag = false
    if tree.status < 0: return
    if tree.entity_length > 0:
        xhtml_abort(tree, -22)
        return
    if tree.depth >= 126:
        xhtml_abort(tree, -7)
        return
    let length: i64 = __volt_strlen(name as string)
    let prefix: string = "http://www.w3.org/1999/xhtml"
    let prefix_length: i64 = __volt_strlen(prefix)
    let html: bool = length > prefix_length and (name[prefix_length] as u8) == 255 as u8 and html_match(name, 0, length, prefix)
    let namespace: i64 = 0
    if html:
        name = name + prefix_length + 1
        length -= prefix_length + 1
    else:
        while namespace < length and (name[namespace] as u8) != 255 as u8: namespace += 1
        if namespace == length: namespace = 0
        else: namespace += 1
    if tree.parent == 0 and (not html or length != 4 or not html_match(name, 0, length, "html")):
        xhtml_abort(tree, -22)
        return
    let offset: i64 = xhtml_append(tree, name, length)
    if offset < 0:
        xhtml_abort(tree, offset)
        return
    let first: i64 = buffer_len(tree.attrs)
    let node: i64 = xhtml_child(tree, HtmlNode(HTML_ELEMENT, tree.parent, -1, -1, -1, offset + namespace, length - namespace, first, 0, 0, 0, 0, 0, -1, true, not html, namespace))
    if node < 0:
        xhtml_abort(tree, node)
        return
    let at: i64 = 0
    while attrs[at] != (0 as ptr<char>):
        if buffer_len(tree.attrs) == HTML_ATTRIBUTE_LIMIT:
            xhtml_abort(tree, -7)
            return
        let key: ptr<char> = attrs[at]
        let size: i64 = __volt_strlen(key as string)
        let xml: string = "http://www.w3.org/XML/1998/namespace"
        let xml_length: i64 = __volt_strlen(xml)
        let start: i64 = tree.bytes.len
        if size > xml_length and (key[xml_length] as u8) == 255 as u8 and html_match(key, 0, size, xml):
            let marker: i64 = xhtml_append(tree, "xml:" as ptr<char>, 4)
            if marker < 0:
                xhtml_abort(tree, marker)
                return
            key = key + xml_length + 1
            size -= xml_length + 1
        let key_start: i64 = xhtml_append(tree, key, size)
        if key_start < 0:
            xhtml_abort(tree, key_start)
            return
        let value: ptr<char> = attrs[at + 1]
        let value_length: i64 = __volt_strlen(value as string)
        let value_start: i64 = xhtml_append(tree, value, value_length)
        if value_start < 0:
            xhtml_abort(tree, value_start)
            return
        let status: i64 = buffer_push(tree.attrs, HtmlAttribute(node, start, tree.bytes.len - value_length - start, value_start, value_length, true, true))
        if status < 0:
            xhtml_abort(tree, status)
            return
        at += 2
    buffer_data(tree.nodes)[node].attribute_count = buffer_len(tree.attrs) - first
    tree.parent = node
    tree.depth += 1

unsafe fn xhtml_stop(data: ptr<char>, name: ptr<char>):
    let tree: ptr<BrowserXhtmlTree> = data as ptr<BrowserXhtmlTree>
    if tree.status < 0: return
    tree.parent = buffer_data(tree.nodes)[tree.parent].parent
    tree.depth -= 1

unsafe fn xhtml_text(data: ptr<char>, text: ptr<char>, size: i32):
    let tree: ptr<BrowserXhtmlTree> = data as ptr<BrowserXhtmlTree>
    if tree.status < 0 or tree.parent == 0 or size <= 0: return
    let length: i64 = size as i64
    let start: i64 = xhtml_append(tree, text, length)
    if start < 0:
        xhtml_abort(tree, start)
        return
    let nodes: ptr<HtmlNode> = buffer_data(tree.nodes)
    let last: i64 = nodes[tree.parent].last_child
    if last >= 0 and nodes[last].kind == HTML_TEXT_NODE:
        # Expat may deliver one text node in multiple chunks, including entity boundaries.
        nodes[last].text_length += length
        return
    let child: i64 = xhtml_child(tree, HtmlNode(HTML_TEXT_NODE, tree.parent, -1, -1, -1, 0, 0, -1, 0, 0, 0, start, length, -1, true, false, 0))
    if child < 0: xhtml_abort(tree, child)

unsafe fn xhtml_doctype(data: ptr<char>, name: ptr<char>, system: ptr<char>, public_id: ptr<char>, internal: i32):
    # Never enable external DTD loading, and stop before reading internal entity declarations.
    if internal != 0: xhtml_abort(data as ptr<BrowserXhtmlTree>, -22)

unsafe fn xhtml_entity(data: ptr<char>, name: ptr<char>, parameter: i32):
    xhtml_abort(data as ptr<BrowserXhtmlTree>, -22)

unsafe fn xhtml_raw(data: ptr<char>, text: ptr<char>, size: i32):
    let tree: ptr<BrowserXhtmlTree> = data as ptr<BrowserXhtmlTree>
    if tree.status < 0 or not tree.checking_tag: return
    # Expat can omit attribute entities and split valid references while transcoding a tag.
    let end: i64 = size as i64
    for i in 0..end:
        let length: i64 = tree.entity_length
        if length == 0:
            if text[i] == '&':
                tree.entity[0] = '&'
                tree.entity_length = 1
        elif length == 1 and text[i] == '#': tree.entity_length = 0  # Expat validates numeric references.
        else:
            if length == 6:
                xhtml_abort(tree, -22)
                return
            tree.entity[length] = text[i]
            tree.entity_length += 1
            if text[i] == ';':
                let raw: ptr<char> = &tree.entity[0]
                let count: i64 = tree.entity_length
                if not (html_match(raw, 0, count, "&amp;") or html_match(raw, 0, count, "&lt;") or html_match(raw, 0, count, "&gt;") or html_match(raw, 0, count, "&quot;") or html_match(raw, 0, count, "&apos;")):
                    xhtml_abort(tree, -22)
                    return
                tree.entity_length = 0

unsafe fn browser_xhtml_parse(source: ptr<ByteBuffer>, nodes: ptr<Buffer<HtmlNode>>, attrs: ptr<Buffer<HtmlAttribute>>, charset: string) -> i64:
    let encoding: ptr<char> = 0 as ptr<char>
    if charset != "": encoding = charset as ptr<char>
    let parser: ptr<char> = XML_ParserCreateNS(encoding, 255 as u8)
    if parser == (0 as ptr<char>): return -12
    defer XML_ParserFree(parser)
    let tree: BrowserXhtmlTree
    tree.parser = parser
    tree.nodes = nodes
    tree.attrs = attrs
    defer bytes_free(&tree.bytes)
    nodes.storage.len = 0
    attrs.storage.len = 0
    let root: i64 = buffer_push(nodes, HtmlNode(HTML_DOCUMENT, -1, -1, -1, -1, 0, 0, -1, 0, 0, 0, 0, 0, -1, true, false, 0))
    if root < 0: return root
    XML_SetUserData(parser, (&tree) as ptr<char>)
    XML_SetElementHandler(parser, callback(xhtml_start), callback(xhtml_stop))
    XML_SetCharacterDataHandler(parser, callback(xhtml_text))
    XML_SetStartDoctypeDeclHandler(parser, callback(xhtml_doctype))
    XML_SetSkippedEntityHandler(parser, callback(xhtml_entity))
    XML_SetDefaultHandler(parser, callback(xhtml_raw))
    let parsed: i32 = XML_Parse(parser, source.data as ptr<char>, (source.len - 1) as i32, 1 as i32)
    if tree.status < 0: return tree.status
    if parsed != 1 as i32: return -22
    if bytes_push(&tree.bytes, 0 as u8) < 0: return -12
    let raw: ByteBuffer = source[0]
    source[0] = tree.bytes
    tree.bytes = raw
    return buffer_len(nodes)
