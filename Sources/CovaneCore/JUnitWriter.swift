import Foundation

/// Encodes a single recorded command run as standard JUnit XML for `TestResults`.
public enum JUnitWriter {
    /// One command invocation recorded by `covane record`.
    public struct RecordedCase: Sendable, Equatable {
        public let suite: String
        public let name: String
        public let classname: String?
        public let seconds: Double
        public let exitStatus: Int32
        public let standardOutput: String
        public let standardError: String
        /// Overrides the default failure message when the command failed to launch or exited non-zero.
        public let failureMessage: String?

        public init(
            suite: String,
            name: String,
            classname: String? = nil,
            seconds: Double,
            exitStatus: Int32,
            standardOutput: String = "",
            standardError: String = "",
            failureMessage: String? = nil
        ) {
            self.suite = suite
            self.name = name
            self.classname = classname
            self.seconds = seconds
            self.exitStatus = exitStatus
            self.standardOutput = standardOutput
            self.standardError = standardError
            self.failureMessage = failureMessage
        }
    }

    /// Returns well-formed JUnit XML (`<testsuites>`) for `recordedCase`, escaping XML
    /// characters and stripping invalid XML 1.0 control characters.
    public static func xml(for recordedCase: RecordedCase) -> String {
        let time = String(
            format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), max(0, recordedCase.seconds))
        let isFailure = recordedCase.exitStatus != 0 || recordedCase.failureMessage != nil
        let failures = isFailure ? 1 : 0
        let suiteAttr = escapingAttribute(recordedCase.suite)
        let nameAttr = escapingAttribute(recordedCase.name)
        let classnameAttr =
            recordedCase.classname.map {
                #" classname="\#(escapingAttribute($0))""#
            } ?? ""

        var lines = [
            #"<?xml version="1.0" encoding="UTF-8"?>"#,
            #"<testsuites tests="1" failures="\#(failures)" errors="0" skipped="0" time="\#(time)">"#,
            #"  <testsuite name="\#(suiteAttr)" tests="1" failures="\#(failures)" errors="0" skipped="0" time="\#(time)">"#,
            #"    <testcase\#(classnameAttr) name="\#(nameAttr)" time="\#(time)">"#,
        ]

        if isFailure {
            let message =
                recordedCase.failureMessage
                ?? "Command exited with status \(recordedCase.exitStatus)"
            let details = [recordedCase.standardError, recordedCase.standardOutput]
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: "\n")
            if details.isEmpty {
                lines.append(#"      <failure message="\#(escapingAttribute(message))" />"#)
            } else {
                lines.append(
                    #"      <failure message="\#(escapingAttribute(message))">\#(escapingText(details))</failure>"#
                )
            }
        }

        let stdout = escapingText(recordedCase.standardOutput)
        if !stdout.isEmpty {
            lines.append("      <system-out>\(stdout)</system-out>")
        }
        let stderr = escapingText(recordedCase.standardError)
        if !stderr.isEmpty {
            lines.append("      <system-err>\(stderr)</system-err>")
        }

        lines.append("    </testcase>")
        lines.append("  </testsuite>")
        lines.append("</testsuites>")
        return lines.joined(separator: "\n") + "\n"
    }

    private static func escapingText(_ text: String) -> String {
        escapeXML(text, forAttribute: false)
    }

    private static func escapingAttribute(_ text: String) -> String {
        escapeXML(text, forAttribute: true)
    }

    private static func escapeXML(_ text: String, forAttribute: Bool) -> String {
        var result = ""
        result.reserveCapacity(text.utf8.count)
        for scalar in text.unicodeScalars where isValidXMLScalar(scalar) {
            switch scalar {
            case "&": result += "&amp;"
            case "<": result += "&lt;"
            case ">": result += "&gt;"
            case "\"" where forAttribute: result += "&quot;"
            case "\n" where forAttribute: result += "&#10;"
            case "\r" where forAttribute: result += "&#13;"
            case "\t" where forAttribute: result += "&#9;"
            default: result.unicodeScalars.append(scalar)
            }
        }
        return result
    }

    /// XML 1.0 valid character ranges: #x9 | #xA | #xD | [#x20-#xD7FF] | [#xE000-#xFFFD] | [#x10000-#x10FFFF].
    private static func isValidXMLScalar(_ scalar: UnicodeScalar) -> Bool {
        let value = scalar.value
        return value == 0x9
            || value == 0xA
            || value == 0xD
            || (0x20...0xD7FF).contains(value)
            || (0xE000...0xFFFD).contains(value)
            || (0x10000...0x10FFFF).contains(value)
    }
}
