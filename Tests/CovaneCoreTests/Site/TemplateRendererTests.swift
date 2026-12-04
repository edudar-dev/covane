import Testing

@testable import CovaneCore

extension Site {
    @Suite struct TemplateRendererTests {
        @Test func rendersEscapedVariablesUsingHTMLRules() throws {
            let renderer = try TemplateRenderer(templates: [
                "greeting": #"<p title="{{title}}">{{body}}</p>"#
            ])
            let output = try renderer.render(
                "greeting",
                with: ["title": #"a "b""#, "body": #"<script>&"</script>"#]
            )
            #expect(
                output
                    == #"<p title="a &quot;b&quot;">&lt;script&gt;&amp;&quot;&lt;/script&gt;</p>"#)
        }

        @Test func rendersTripleBracesWithoutEscaping() throws {
            let renderer = try TemplateRenderer(templates: [
                "raw": "<div>{{{html}}}</div>"
            ])
            let output = try renderer.render("raw", with: ["html": "<span>ok</span>"])
            #expect(output == "<div><span>ok</span></div>")
        }

        @Test func rendersBooleanSections() throws {
            let renderer = try TemplateRenderer(templates: [
                "page": "{{#show}}yes{{/show}}{{^show}}no{{/show}}"
            ])
            #expect(try renderer.render("page", with: ["show": true]) == "yes")
            #expect(try renderer.render("page", with: ["show": false]) == "no")
        }

        @Test func rendersArraySectionsAndCurrentItemDot() throws {
            let renderer = try TemplateRenderer(templates: [
                "list": "<ul>{{#items}}<li>{{.}}</li>{{/items}}</ul>{{^items}}empty{{/items}}",
                "objects": "{{#rows}}[{{name}}:{{shared}}]{{/rows}}",
            ])
            #expect(
                try renderer.render("list", with: ["items": ["a", "<b>"]])
                    == "<ul><li>a</li><li>&lt;b&gt;</li></ul>"
            )
            #expect(try renderer.render("list", with: ["items": []]) == "<ul></ul>empty")
            #expect(
                try renderer.render(
                    "objects",
                    with: [
                        "shared": "S",
                        "rows": [["name": "one"], ["name": "two"]],
                    ]
                ) == "[one:S][two:S]"
            )
        }

        @Test func rendersObjectSectionsWithScopeFallback() throws {
            let renderer = try TemplateRenderer(templates: [
                "card": "{{#user}}{{name}} ({{site}}){{/user}}"
            ])
            let output = try renderer.render(
                "card",
                with: ["site": "Covane", "user": ["name": "Ada"]]
            )
            #expect(output == "Ada (Covane)")
        }

        @Test func treatsMissingAndEmptyValuesAsFalsyInSections() throws {
            let renderer = try TemplateRenderer(templates: [
                "empty":
                    "{{#missing}}x{{/missing}}{{#blank}}y{{/blank}}"
                    + "{{^missing}}no-m{{/missing}}{{^blank}}no-b{{/blank}}"
            ])
            #expect(try renderer.render("empty", with: ["blank": ""]) == "no-mno-b")
        }

        @Test func rendersStringSectionWithCurrentItemDot() throws {
            let renderer = try TemplateRenderer(templates: [
                "badge": "{{#label}}<span>{{.}}</span>{{/label}}"
            ])
            #expect(
                try renderer.render("badge", with: ["label": "a & b"]) == "<span>a &amp; b</span>")
            #expect(try renderer.render("badge", with: ["label": ""]) == "")
        }

        @Test func rendersPartialsWithCurrentScope() throws {
            let renderer = try TemplateRenderer(templates: [
                "page": "<header>{{>partials/badge}}</header>",
                "partials/badge": "<span>{{label}}</span>",
            ])
            let rendered = try renderer.render("page", with: ["label": "OK"])
            #expect(rendered == "<header><span>OK</span></header>")
        }

        @Test func ignoresComments() throws {
            let renderer = try TemplateRenderer(templates: [
                "comment": "A{{! ignored comment }}B"
            ])
            #expect(try renderer.render("comment", with: [:]) == "AB")
        }

        @Test func rendersLayoutWrapperAroundContent() throws {
            let renderer = try TemplateRenderer(templates: [
                "layout": "<html><title>{{title}}</title><body>{{{content}}}</body></html>",
                "child": "<p>{{message}}</p>",
            ])
            let output = try renderer.render(
                "child",
                inLayout: "layout",
                with: ["title": "Home", "message": "Hi & welcome"]
            )
            #expect(
                output == "<html><title>Home</title><body><p>Hi &amp; welcome</p></body></html>")
        }

        @Test func throwsOnMissingTemplateOrPartialOrCycle() throws {
            let renderer = try TemplateRenderer(templates: [
                "usesMissing": "{{>nope}}",
                "cycleA": "{{>cycleB}}",
                "cycleB": "{{>cycleA}}",
            ])
            #expect(throws: TemplateError.missingTemplate("unknown")) {
                try renderer.render("unknown", with: [:])
            }
            #expect(throws: TemplateError.missingPartial("nope", inTemplate: "usesMissing")) {
                try renderer.render("usesMissing", with: [:])
            }
            #expect(throws: TemplateError.cyclicPartial("cycleA")) {
                try renderer.render("cycleA", with: [:])
            }
        }

        @Test func throwsOnInvalidMustacheSyntax() {
            #expect(throws: TemplateError.unclosedTag(inTemplate: "bad")) {
                _ = try TemplateRenderer(templates: ["bad": "hello {{name"])
            }
            #expect(throws: TemplateError.emptyTag(inTemplate: "bad")) {
                _ = try TemplateRenderer(templates: ["bad": "hello {{ }}"])
            }
            #expect(throws: TemplateError.unclosedSection("x", inTemplate: "bad")) {
                _ = try TemplateRenderer(templates: ["bad": "{{#x}}hi"])
            }
            #expect(throws: TemplateError.unexpectedClosingSection("x", inTemplate: "bad")) {
                _ = try TemplateRenderer(templates: ["bad": "hi{{/x}}"])
            }
            #expect(
                throws: TemplateError.mismatchedSection(
                    expected: "x", found: "y", inTemplate: "bad")
            ) {
                _ = try TemplateRenderer(templates: ["bad": "{{#x}}hi{{/y}}"])
            }
        }

        @Test func embeddedTemplatesParseCleanlyAndIncludeCoreTemplates() throws {
            let templates = EmbeddedWebAssets.templates
            #expect(templates["layout"] != nil)
            #expect(templates["partials/site-header"] != nil)
            #expect(templates["unavailable"] != nil)
            #expect(templates["root-redirect"] != nil)

            _ = try TemplateRenderer(templates: templates)
        }

        @Test func rendersDottedKeysAndIgnoresNonObjectIntermediates() throws {
            let renderer = try TemplateRenderer(templates: [
                "dotted": "{{user.name}}|{{user.missing}}|{{flat.sub}}"
            ])
            let output = try renderer.render(
                "dotted",
                with: ["user": ["name": "Ada"], "flat": "text"]
            )
            #expect(output == "Ada||")
        }

        @Test func rendersBooleanVariablesAsText() throws {
            let renderer = try TemplateRenderer(templates: [
                "flags": "{{yesFlag}}/{{noFlag}}"
            ])
            let output = try renderer.render(
                "flags",
                with: ["yesFlag": true, "noFlag": false]
            )
            #expect(output == "true/false")
        }

        @Test func templateErrorDescriptionsExplainEachFailure() {
            let errors: [(TemplateError, String)] = [
                (.missingTemplate("home"), "Missing template 'home'"),
                (
                    .missingPartial("nav", inTemplate: "home"),
                    "Missing partial 'nav' referenced in 'home'"
                ),
                (.unclosedTag(inTemplate: "home"), "Unclosed Mustache tag in 'home'"),
                (
                    .unclosedSection("items", inTemplate: "home"),
                    "Unclosed section '{{#items}}' in 'home'"
                ),
                (
                    .unexpectedClosingSection("items", inTemplate: "home"),
                    "Unexpected closing section '{{/items}}' in 'home'"
                ),
                (
                    .mismatchedSection(expected: "a", found: "b", inTemplate: "home"),
                    "Mismatched section in 'home': expected '{{/a}}', found '{{/b}}'"
                ),
                (.emptyTag(inTemplate: "home"), "Empty Mustache tag in 'home'"),
                (.cyclicPartial("nav"), "Cyclic partial inclusion involving 'nav'"),
            ]
            for (error, expected) in errors {
                #expect(error.description == expected)
            }
        }

    }
}
