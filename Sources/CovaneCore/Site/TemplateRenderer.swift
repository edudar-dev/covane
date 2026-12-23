import Foundation

/// A typed view-model value passed into `TemplateRenderer`.
enum TemplateValue: Sendable, Equatable {
    case string(String)
    case bool(Bool)
    case array([TemplateValue])
    case object([String: TemplateValue])
}

extension TemplateValue: ExpressibleByStringLiteral {
    init(stringLiteral value: String) {
        self = .string(value)
    }
}

extension TemplateValue: ExpressibleByBooleanLiteral {
    init(booleanLiteral value: Bool) {
        self = .bool(value)
    }
}

extension TemplateValue: ExpressibleByArrayLiteral {
    init(arrayLiteral elements: TemplateValue...) {
        self = .array(elements)
    }
}

extension TemplateValue: ExpressibleByDictionaryLiteral {
    init(dictionaryLiteral elements: (String, TemplateValue)...) {
        self = .object(Dictionary(uniqueKeysWithValues: elements))
    }
}

/// Errors reported while parsing or rendering Mustache templates.
enum TemplateError: Error, Equatable, CustomStringConvertible {
    case missingTemplate(String)
    case missingPartial(String, inTemplate: String)
    case unclosedTag(inTemplate: String)
    case unclosedSection(String, inTemplate: String)
    case unexpectedClosingSection(String, inTemplate: String)
    case mismatchedSection(expected: String, found: String, inTemplate: String)
    case emptyTag(inTemplate: String)
    case cyclicPartial(String)

    var description: String {
        switch self {
        case .missingTemplate(let name):
            "Missing template '\(name)'"
        case .missingPartial(let partial, let template):
            "Missing partial '\(partial)' referenced in '\(template)'"
        case .unclosedTag(let template):
            "Unclosed Mustache tag in '\(template)'"
        case .unclosedSection(let section, let template):
            "Unclosed section '{{#\(section)}}' in '\(template)'"
        case .unexpectedClosingSection(let section, let template):
            "Unexpected closing section '{{/\(section)}}' in '\(template)'"
        case .mismatchedSection(let expected, let found, let template):
            "Mismatched section in '\(template)': expected '{{/\(expected)}}', found '{{/\(found)}}'"
        case .emptyTag(let template):
            "Empty Mustache tag in '\(template)'"
        case .cyclicPartial(let name):
            "Cyclic partial inclusion involving '\(name)'"
        }
    }
}

/// Synchronous, I/O-free Mustache-subset renderer.
///
/// Supports `{{var}}` (HTML-escaped via `escapingHTML`), `{{{raw}}}`, `{{#section}}`,
/// `{{^inverted}}`, `{{>partial}}`, `{{!comment}}` and `{{.}}` for the current context.
/// Empty strings, `false`, empty arrays and missing keys are falsy in sections.
struct TemplateRenderer: Sendable {
    private enum Token: Sendable {
        case text(String)
        case variable(String, escaped: Bool)
        case section(String, [Token])
        case invertedSection(String, [Token])
        case partial(String)
    }

    private struct SectionFrame {
        let key: String
        let inverted: Bool
        var tokens: [Token] = []
    }

    static let embedded: TemplateRenderer = {
        do {
            return try TemplateRenderer(templates: EmbeddedWebAssets.templates)
        } catch {
            preconditionFailure("Embedded web templates failed to parse: \(error)")
        }
    }()

    private let parsedTemplates: [String: [Token]]

    /// Parses all templates upfront into an immutable store.
    /// - Throws: `TemplateError` on invalid Mustache syntax.
    init(templates: [String: String]) throws {
        var parsed: [String: [Token]] = [:]
        parsed.reserveCapacity(templates.count)
        for (name, source) in templates {
            parsed[name] = try Self.parse(source, templateName: name)
        }
        self.parsedTemplates = parsed
    }

    /// Renders `name` using `context`.
    /// - Throws: `TemplateError.missingTemplate`, `.missingPartial`, or `.cyclicPartial`.
    func render(_ name: String, with context: TemplateValue) throws -> String {
        guard let tokens = parsedTemplates[name] else {
            throw TemplateError.missingTemplate(name)
        }
        var output = ""
        try renderTokens(
            tokens, templateName: name, stack: [context], activePartials: [name], into: &output)
        return output
    }

    /// Renders `name` using `context`, then wraps its output as `content` inside `layoutName`.
    func render(
        _ name: String, inLayout layoutName: String, with context: [String: TemplateValue]
    ) throws -> String {
        let body = try render(name, with: .object(context))
        var layoutContext = context
        layoutContext["content"] = .string(body)
        return try render(layoutName, with: .object(layoutContext))
    }

    /// Renders an embedded template, failing fast if a template or partial name is invalid.
    func renderEmbedded(_ name: String, with context: TemplateValue) -> String {
        do {
            return try render(name, with: context)
        } catch {
            preconditionFailure("Failed to render embedded template '\(name)': \(error)")
        }
    }

    /// Renders an embedded template as a whole page, inside the shared layout, failing fast
    /// on template errors.
    ///
    /// Not an overload of `renderEmbedded`: a dictionary literal would pick this one and
    /// wrap a fragment in the layout.
    func renderEmbeddedPage(_ name: String, with context: [String: TemplateValue]) -> String {
        do {
            return try render(name, inLayout: "layout", with: context)
        } catch {
            preconditionFailure("Failed to render embedded template '\(name)': \(error)")
        }
    }

    private static func parse(_ source: String, templateName: String) throws -> [Token] {
        var rootTokens: [Token] = []
        var sectionStack: [SectionFrame] = []
        var cursor = source.startIndex

        func append(_ token: Token) {
            if sectionStack.isEmpty {
                rootTokens.append(token)
            } else {
                sectionStack[sectionStack.count - 1].tokens.append(token)
            }
        }

        while let openRange = source.range(of: "{{", range: cursor..<source.endIndex) {
            if cursor < openRange.lowerBound {
                append(.text(String(source[cursor..<openRange.lowerBound])))
            }

            let isTriple = source[openRange.upperBound...].hasPrefix("{")
            let contentStart =
                isTriple ? source.index(after: openRange.upperBound) : openRange.upperBound
            let closeDelimiter = isTriple ? "}}}" : "}}"
            let searchRange = contentStart..<source.endIndex
            guard let closeRange = source.range(of: closeDelimiter, range: searchRange) else {
                throw TemplateError.unclosedTag(inTemplate: templateName)
            }
            cursor = closeRange.upperBound

            let tag = String(source[contentStart..<closeRange.lowerBound])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !tag.isEmpty else {
                throw TemplateError.emptyTag(inTemplate: templateName)
            }

            if isTriple {
                append(.variable(tag, escaped: false))
                continue
            }

            let prefix = tag.first
            let key = String(tag.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
            switch prefix {
            case "!":
                continue
            case "#":
                guard !key.isEmpty else { throw TemplateError.emptyTag(inTemplate: templateName) }
                sectionStack.append(SectionFrame(key: key, inverted: false))
            case "^":
                guard !key.isEmpty else { throw TemplateError.emptyTag(inTemplate: templateName) }
                sectionStack.append(SectionFrame(key: key, inverted: true))
            case "/":
                guard !key.isEmpty else { throw TemplateError.emptyTag(inTemplate: templateName) }
                guard let frame = sectionStack.popLast() else {
                    throw TemplateError.unexpectedClosingSection(key, inTemplate: templateName)
                }
                guard frame.key == key else {
                    throw TemplateError.mismatchedSection(
                        expected: frame.key, found: key, inTemplate: templateName)
                }
                append(
                    frame.inverted
                        ? .invertedSection(frame.key, frame.tokens)
                        : .section(frame.key, frame.tokens))
            case ">":
                guard !key.isEmpty else { throw TemplateError.emptyTag(inTemplate: templateName) }
                append(.partial(key))
            default:
                append(.variable(tag, escaped: true))
            }
        }

        if cursor < source.endIndex {
            append(.text(String(source[cursor..<source.endIndex])))
        }
        if let unclosed = sectionStack.last {
            throw TemplateError.unclosedSection(unclosed.key, inTemplate: templateName)
        }
        return rootTokens
    }

    private func renderTokens(
        _ tokens: [Token], templateName: String, stack: [TemplateValue],
        activePartials: Set<String>, into output: inout String
    ) throws {
        for token in tokens {
            switch token {
            case .text(let literal):
                output += literal
            case .variable(let key, let escaped):
                let raw = stringValue(resolve(key, in: stack))
                output += escaped ? escapingHTML(raw) : raw
            case .section(let key, let body):
                try renderSection(
                    value: resolve(key, in: stack), body: body, templateName: templateName,
                    stack: stack, activePartials: activePartials, into: &output)
            case .invertedSection(let key, let body):
                if !isTruthy(resolve(key, in: stack)) {
                    try renderTokens(
                        body, templateName: templateName, stack: stack,
                        activePartials: activePartials, into: &output)
                }
            case .partial(let partialName):
                guard !activePartials.contains(partialName) else {
                    throw TemplateError.cyclicPartial(partialName)
                }
                guard let partialTokens = parsedTemplates[partialName] else {
                    throw TemplateError.missingPartial(partialName, inTemplate: templateName)
                }
                var nestedPartials = activePartials
                nestedPartials.insert(partialName)
                try renderTokens(
                    partialTokens, templateName: partialName, stack: stack,
                    activePartials: nestedPartials, into: &output)
            }
        }
    }

    private func renderSection(
        value: TemplateValue?, body: [Token], templateName: String, stack: [TemplateValue],
        activePartials: Set<String>, into output: inout String
    ) throws {
        switch value {
        case nil, .bool(false), .string(""):
            return
        case .bool(true):
            try renderTokens(
                body, templateName: templateName, stack: stack,
                activePartials: activePartials, into: &output)
        case .string:
            guard let value else { return }
            try renderTokens(
                body, templateName: templateName, stack: stack + [value],
                activePartials: activePartials, into: &output)
        case .array(let items):
            for item in items {
                try renderTokens(
                    body, templateName: templateName, stack: stack + [item],
                    activePartials: activePartials, into: &output)
            }
        case .object:
            guard let value else { return }
            try renderTokens(
                body, templateName: templateName, stack: stack + [value],
                activePartials: activePartials, into: &output)
        }
    }

    private func resolve(_ key: String, in stack: [TemplateValue]) -> TemplateValue? {
        if key == "." {
            return stack.last
        }
        let parts = key.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard let first = parts.first else { return nil }
        for frame in stack.reversed() {
            guard case .object(let dict) = frame, let start = dict[first] else { continue }
            var current: TemplateValue? = start
            for part in parts.dropFirst() {
                guard case .object(let nested) = current else {
                    current = nil
                    break
                }
                current = nested[part]
            }
            return current
        }
        return nil
    }

    private func isTruthy(_ value: TemplateValue?) -> Bool {
        switch value {
        case nil, .bool(false), .string(""):
            false
        case .array(let items):
            !items.isEmpty
        case .bool(true), .string, .object:
            true
        }
    }

    private func stringValue(_ value: TemplateValue?) -> String {
        switch value {
        case .string(let text):
            text
        case .bool(let flag):
            flag ? "true" : "false"
        case nil, .array, .object:
            ""
        }
    }
}
