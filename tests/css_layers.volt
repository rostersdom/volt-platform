use browser_styles

unsafe fn expect_layer_color(css: string, expected: string, label: string):
    let html: string = "<p id=target>x</p>"
    let nodes: [8]HtmlNode
    let attributes: [4]HtmlAttribute
    let node_count: i64 = html_parse(html, &nodes[0], 8, &attributes[0], 4)
    let rules: [16]CssRule
    let selectors: [16]CssSelector
    let declarations: [32]CssDeclaration
    let buffers: CssBuffers = CssBuffers(&rules[0], 16, &selectors[0], 16, &declarations[0], 32)
    let rule_count: i64 = css_parse(css, &buffers)
    if rule_count <= 0: panic(label)
    let selector_count: i64 = 0
    let declaration_count: i64 = 0
    for i in 0..rule_count:
        selector_count += rules[i].selector_count
        declaration_count += rules[i].declaration_count
    let context: CssCascadeContext = CssCascadeContext(css, &rules[0], rule_count, &selectors[0], selector_count, &declarations[0], declaration_count, html, &nodes[0], &attributes[0], node_count, 1)
    match css_cascade_property(&context, "color"):
        Ok(index):
            if index < 0 or not css_value_equal(css, &declarations[index], expected): panic(label)
        Err(error): panic(label)

unsafe fn add_layer_sheet(sheet: ptr<BrowserStyleSheet>, css: string, media: i64) -> i64:
    return browser_sheet_add(sheet, css as ptr<char>, __volt_strlen(css), media)

unsafe fn check_browser_layer_cascade():
    let sheet: BrowserStyleSheet
    defer browser_sheet_free(&sheet)
    if browser_sheet_reset(&sheet) != 0: panic("reset layer test stylesheet")
    let all: i64 = CSS_MEDIA_TRUE
    if add_layer_sheet(&sheet, "#target{display:none;width:1px}", all) != 0: panic("default stylesheet")
    sheet.defaults = sheet.counts.rule_count
    let overflow: string = "@layer second; #target{width:90px} " + "@layer overflow;" * 1024
    if add_layer_sheet(&sheet, overflow, all) != -7: panic("layer metadata budget")
    let source_media: string = "(width >= 600px), print"
    let media: i64 = css_media_parse(source_media as ptr<char>, 0, __volt_strlen(source_media), &sheet.media, all)
    if media <= 0 or add_layer_sheet(&sheet, "@layer second;", media) != 0: panic("conditions on the source")
    let first: string = "@supports (display:unknown){@layer second;} @media (max-width:300px){@layer second{}} @layer first,second; @layer first { p{width:11px; --tone:#aa0000!important; margin:1px!important; padding:2px!important; height:31px; display:block} }"
    if add_layer_sheet(&sheet, first, all) != 0: panic("first author stylesheet")
    let second: string = "@layer second {#target{width:22px; --tone:#22bb11 !/**/ IMPORTANT; margin:2px!important; padding:4px!important; height:41px!important}} #target{--tone:#333; margin:8px!important; padding:8px!important} p{color:var(--tone)!important}"
    if add_layer_sheet(&sheet, second, all) != 0: panic("second author stylesheet")
    if add_layer_sheet(&sheet, "@layer second {#target{width:calc(20px + 4px)} p{width:25px}}", all) != 0: panic("reopen author layer")

    let nodes: [8]HtmlNode
    let attributes: [4]HtmlAttribute
    let styles: [8]BrowserStyle
    let math: Buffer<WebMathNode>
    defer buffer_free(&math)
    let generated: WebGenerated
    defer buffer_free(&generated.slots)
    defer buffer_free(&generated.entries)
    defer bytes_free(&generated.text)
    let layout: CssLayoutContext
    layout.html_source = "<p id=target style='color:#ff8800;padding-left:11px!important;height:20px'>x</p>"
    layout.nodes = &nodes[0]
    layout.node_count = html_parse(layout.html_source, &nodes[0], 8, &attributes[0], 4)
    if not browser_media_changed(&sheet, 400, 480, 640, 480) or not browser_media_changed(&sheet, 400, 480, 280, 480) or browser_media_changed(&sheet, 400, 480, 500, 480):
        panic("order-only media invalidation")
    layout.viewport_width = 400
    if browser_visual_styles(&sheet, &layout, &attributes[0], &styles[0], 480, 0 as ptr<HttpTransfer>, &math, &generated) != 0: panic("narrow layer cascade")
    if styles[1].width != 24 or styles[1].color != 0xaa0000 or styles[1].margin[0] != 1 or styles[1].padding[1] != 2:
        panic("normal and important ordering across sources with var, shorthands and longhands")
    if styles[1].display != WEB_BLOCK or styles[1].height != 41 or styles[1].padding[3] != 11:
        panic("normal defaults, important author stylesheet, and important style attribute")
    layout.viewport_width = 640
    if browser_visual_styles(&sheet, &layout, &attributes[0], &styles[0], 480, 0 as ptr<HttpTransfer>, &math, &generated) != 0: panic("wide layer cascade")
    if styles[1].width != 11 or styles[1].color != 0x22bb11 or styles[1].margin[0] != 2 or styles[1].padding[1] != 4:
        panic("sheet media bounds change both normal and important layer order")
    layout.viewport_width = 280
    if browser_visual_styles(&sheet, &layout, &attributes[0], &styles[0], 480, 0 as ptr<HttpTransfer>, &math, &generated) != 0: panic("small layer cascade")
    if styles[1].width != 11 or styles[1].color != 0x22bb11:
        panic("an empty layer in a media group changes the layer order")
    if add_layer_sheet(&sheet, "@media (height > 480px) { @layer early; } @layer late, early; @layer early {p{width:38px}} @layer late {p{width:48px}}", all) != 0:
        panic("height-conditioned layer order")
    if not browser_media_changed(&sheet, 400, 480, 400, 481) or browser_media_changed(&sheet, 400, 480, 400, 470):
        panic("order-only height media invalidation")
    layout.viewport_width = 400
    if browser_visual_styles(&sheet, &layout, &attributes[0], &styles[0], 480, 0 as ptr<HttpTransfer>, &math, &generated) != 0 or styles[1].width != 38:
        panic("inactive layer must not affect ordering")
    if browser_visual_styles(&sheet, &layout, &attributes[0], &styles[0], 481, 0 as ptr<HttpTransfer>, &math, &generated) != 0 or styles[1].width != 48:
        panic("height recascade must recompute layer ordering")

fn main() -> i64:
    unsafe:
        expect_layer_color("@layer base, theme; @layer theme {p{color:green}} @layer base {#target{color:red}}", "green", "later layer before selector specificity")
        expect_layer_color("p{color:green} @layer base {#target{color:red}}", "green", "unlayered normal wins over layers")
        expect_layer_color("@layer base, theme; @layer theme {#target{color:red!important}} @layer base {p{color:green !/**/ IMPORTANT}} #target{color:red!important}", "green", "earlier important layer wins even over unlayered important")
        expect_layer_color("@layer skin { @layer a,b; @layer b{p{color:red}} @layer a{#target{color:red}} p{color:green} }", "green", "parent declarations form the final sublayer")
        expect_layer_color("@layer skin {p{color:red!important} @layer a,b;} @layer skin.b {#target{color:red!important}} @layer skin.a {p{color:green!important}}", "green", "dotted names reopen nested important layers")
        expect_layer_color("@layer { #target{color:red} } @layer /**/ { p{color:green} }", "green", "anonymous layers do not merge")
        expect_layer_color("@layer {@layer inner{#target{color:red}}} @layer {@layer inner{p{color:green}}}", "green", "nested names cannot escape their anonymous parents")
        expect_layer_color("@layer Theme { p{color:green} } @layer theme { #target{color:red} } @layer Theme { #target{color:green} }", "red", "layer names are case-sensitive")
        expect_layer_color("@layer second, ; @layer 123 {#target{color:red!important}} @layer first {p{color:red}} @layer second {p{color:green}}", "green", "invalid layer prelude must not reserve a name or leak declarations")
        expect_layer_color("@layer a.b.c.d.e.f.g.h.i {p{color:red!important}} @layer a.b.c.d.e.f.g.h {p{color:green}}", "green", "over-deep layer names are skipped")
        expect_layer_color("@layer base {p{color:red;} #target{color:blue} #target{color:yellow;color:green} p{color:red}}", "green", "specificity and declaration order within one layer")
        check_browser_layer_cascade()
    print("css cascade layers ok")
    return 0
