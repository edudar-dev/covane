import Foundation

/// An sRGB colour, measured for how it reads beside others.
struct ReportColour {
    private static let hexLength = 7

    private let red: Double
    private let green: Double
    private let blue: Double

    /// `#RRGGBB`, or nil for any other text.
    init?(hex: String) {
        guard hex.count == Self.hexLength, hex.first == "#",
            hex.dropFirst().allSatisfy({ $0.isASCII && $0.isHexDigit }),
            let packed = UInt32(hex.dropFirst(), radix: 16)
        else { return nil }
        let linear = [16, 8, 0].map { shift in
            let channel = Double((packed >> shift) & 255) / 255
            return channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        (red, green, blue) = (linear[0], linear[1], linear[2])
    }

    /// An OKLCH colour, as the stylesheet writes the brand colours, clipped to sRGB.
    init(lightness: Double, chroma: Double, hue: Double) {
        let radians = hue * .pi / 180
        let a = chroma * cos(radians)
        let b = chroma * sin(radians)
        // Björn Ottosson's OKLab to linear sRGB matrices.
        let l = pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m = pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(lightness - 0.0894841775 * a - 1.2914855480 * b, 3)
        func clipped(_ channel: Double) -> Double { min(max(channel, 0), 1) }
        red = clipped(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s)
        green = clipped(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s)
        blue = clipped(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)
    }

    /// WCAG relative luminance, 0 for black to 1 for white.
    var luminance: Double { 0.2126 * red + 0.7152 * green + 0.0722 * blue }

    /// WCAG contrast ratio, 1 for equal luminance to 21 for black on white.
    func contrast(with other: ReportColour) -> Double {
        let flare = 0.05
        return (max(luminance, other.luminance) + flare)
            / (min(luminance, other.luminance) + flare)
    }

    /// The distance in OKLab; about 0.02 is just noticeable.
    func difference(from other: ReportColour) -> Double {
        let own = oklab
        let others = other.oklab
        return hypot(hypot(own.l - others.l, own.a - others.a), own.b - others.b)
    }

    private var oklab: (l: Double, a: Double, b: Double) {
        let l = cbrt(0.4122214708 * red + 0.5363325363 * green + 0.0514459929 * blue)
        let m = cbrt(0.2119034982 * red + 0.6806995451 * green + 0.1073969566 * blue)
        let s = cbrt(0.0883024619 * red + 0.2817188376 * green + 0.6299787005 * blue)
        return (
            0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
            1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
            0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        )
    }
}
