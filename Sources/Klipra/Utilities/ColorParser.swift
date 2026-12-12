import AppKit
import SwiftUI

struct ParsedColor: Equatable {
    let red: Double     // 0...1
    let green: Double   // 0...1
    let blue: Double    // 0...1
    let alpha: Double   // 0...1

    var hexString: String {
        let r = Int(round(red * 255))
        let g = Int(round(green * 255))
        let b = Int(round(blue * 255))
        let a = Int(round(alpha * 255))
        if a < 255 {
            return String(format: "#%02X%02X%02X%02X", r, g, b, a)
        }
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    var rgbString: String {
        let r = Int(round(red * 255))
        let g = Int(round(green * 255))
        let b = Int(round(blue * 255))
        if alpha < 0.999 {
            return String(format: "rgba(%d, %d, %d, %.2f)", r, g, b, alpha)
        }
        return "rgb(\(r), \(g), \(b))"
    }

    var hslString: String {
        let (h, s, l) = hslComponents
        let hi = Int(round(h)) % 360
        let si = Int(round(s * 100))
        let li = Int(round(l * 100))
        return "hsl(\(hi)°, \(si)%, \(li)%)"
    }

    var swiftUIString: String {
        if alpha < 0.999 {
            return String(format: "Color(red: %.3f, green: %.3f, blue: %.3f, opacity: %.2f)", red, green, blue, alpha)
        }
        return String(format: "Color(red: %.3f, green: %.3f, blue: %.3f)", red, green, blue)
    }

    var cssVariableString: String {
        "--color-primary: \(hexString);"
    }

    /// Hue (0...360), Saturation (0...1), Lightness (0...1).
    var hslComponents: (h: Double, s: Double, l: Double) {
        let maxC = max(red, green, blue)
        let minC = min(red, green, blue)
        let delta = maxC - minC
        let l = (maxC + minC) / 2.0
        var h: Double = 0
        var s: Double = 0

        if delta > 0.0001 {
            s = delta / (1.0 - abs(2.0 * l - 1.0))
            if maxC == red {
                h = 60.0 * (((green - blue) / delta).truncatingRemainder(dividingBy: 6.0))
            } else if maxC == green {
                h = 60.0 * (((blue - red) / delta) + 2.0)
            } else {
                h = 60.0 * (((red - green) / delta) + 4.0)
            }
            if h < 0 { h += 360.0 }
        }
        return (h, s, l)
    }

    static func fromHSL(h: Double, s: Double, l: Double, alpha: Double = 1.0) -> ParsedColor {
        let hue = ((h.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360)
        let sat = max(0, min(1, s))
        let light = max(0, min(1, l))
        let c = (1.0 - abs(2.0 * light - 1.0)) * sat
        let x = c * (1.0 - abs((hue / 60.0).truncatingRemainder(dividingBy: 2.0) - 1.0))
        let m = light - c / 2.0
        let (r1, g1, b1): (Double, Double, Double)
        switch hue {
        case 0..<60: (r1, g1, b1) = (c, x, 0)
        case 60..<120: (r1, g1, b1) = (x, c, 0)
        case 120..<180: (r1, g1, b1) = (0, c, x)
        case 180..<240: (r1, g1, b1) = (0, x, c)
        case 240..<300: (r1, g1, b1) = (x, 0, c)
        default: (r1, g1, b1) = (c, 0, x)
        }
        return ParsedColor(red: r1 + m, green: g1 + m, blue: b1 + m, alpha: alpha)
    }

    /// Complementary & analogous color harmony swatches.
    var harmonyPalette: [ParsedColor] {
        let (h, s, l) = hslComponents
        return [
            Self.fromHSL(h: h - 30, s: s, l: l, alpha: alpha),
            self,
            Self.fromHSL(h: h + 30, s: s, l: l, alpha: alpha),
            Self.fromHSL(h: h + 180, s: s, l: l, alpha: alpha)
        ]
    }

    /// Nearest standard Tailwind CSS palette token name (e.g. `indigo-500`, `emerald-500`).
    var nearestTailwindName: String {
        let swatches: [(String, Double, Double, Double)] = [
            ("slate-900", 15, 23, 42), ("slate-500", 100, 116, 139), ("slate-200", 226, 232, 240),
            ("zinc-900", 24, 24, 27), ("neutral-500", 115, 115, 115), ("white", 255, 255, 255), ("black", 0, 0, 0),
            ("red-500", 239, 68, 68), ("orange-500", 249, 115, 22), ("amber-500", 245, 158, 11),
            ("yellow-400", 250, 204, 21), ("lime-500", 132, 204, 22), ("green-500", 34, 197, 94),
            ("emerald-500", 16, 185, 129), ("teal-500", 20, 184, 166), ("cyan-500", 6, 182, 212),
            ("sky-500", 14, 165, 233), ("blue-500", 59, 130, 246), ("blue-600", 37, 99, 235),
            ("indigo-500", 99, 102, 241), ("violet-500", 139, 92, 246), ("purple-600", 147, 51, 234),
            ("fuchsia-500", 217, 70, 239), ("pink-500", 236, 72, 153), ("rose-500", 244, 63, 94)
        ]
        let r255 = red * 255
        let g255 = green * 255
        let b255 = blue * 255
        var bestName = "custom"
        var bestDist = Double.greatestFiniteMagnitude
        for (name, sr, sg, sb) in swatches {
            let dr = r255 - sr
            let dg = g255 - sg
            let db = b255 - sb
            let dist = dr * dr + dg * dg + db * db
            if dist < bestDist {
                bestDist = dist
                bestName = name
            }
        }
        return bestName
    }

    var luminance: Double {
        0.2126 * red + 0.7152 * green + 0.0722 * blue
    }

    var nsColorString: String {
        String(format: "NSColor(srgbRed: %.3f, green: %.3f, blue: %.3f, alpha: %.2f)", red, green, blue, alpha)
    }

    var uiColorString: String {
        String(format: "UIColor(red: %.3f, green: %.3f, blue: %.3f, alpha: %.2f)", red, green, blue, alpha)
    }

    var cmykString: String {
        let k = 1.0 - max(red, green, blue)
        if k >= 0.9999 {
            return "cmyk(0%, 0%, 0%, 100%)"
        }
        let denom = 1.0 - k
        let c = max(0, min(1, (1.0 - red - k) / denom))
        let m = max(0, min(1, (1.0 - green - k) / denom))
        let y = max(0, min(1, (1.0 - blue - k) / denom))
        return String(
            format: "cmyk(%d%%, %d%%, %d%%, %d%%)",
            Int(round(c * 100)),
            Int(round(m * 100)),
            Int(round(y * 100)),
            Int(round(k * 100))
        )
    }

    /// Modern CSS Color 4 OKLCH representation (e.g. `oklch(58.5% 0.204 277.1)`).
    var oklchString: String {
        func toLinear(_ c: Double) -> Double {
            c <= 0.04045 ? (c / 12.92) : pow((c + 0.055) / 1.055, 2.4)
        }
        let lr = toLinear(red)
        let lg = toLinear(green)
        let lb = toLinear(blue)

        let l = 0.4122214708 * lr + 0.5363325363 * lg + 0.0514459929 * lb
        let m = 0.2119034982 * lr + 0.6806995451 * lg + 0.1073969566 * lb
        let s = 0.0883024619 * lr + 0.2817188376 * lg + 0.6299787005 * lb

        let l_ = cbrt(l)
        let m_ = cbrt(m)
        let s_ = cbrt(s)

        let okL = 0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_
        let okA = 1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_
        let okB = 0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_

        let chroma = sqrt(okA * okA + okB * okB)
        var hue = atan2(okB, okA) * 180.0 / .pi
        if hue < 0 { hue += 360.0 }
        let clampedL = max(0, min(1, okL)) * 100.0
        if chroma < 0.0005 {
            return String(format: "oklch(%.1f%% 0 0)", clampedL)
        }
        return String(format: "oklch(%.1f%% %.3f %.1f)", clampedL, chroma, hue)
    }

    var isLight: Bool {
        luminance > 0.62
    }

    /// Relative luminance per WCAG 2.1 specification (sRGB linearized).
    var wcagLuminance: Double {
        func linearize(_ c: Double) -> Double {
            c <= 0.03928 ? (c / 12.92) : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearize(red) + 0.7152 * linearize(green) + 0.0722 * linearize(blue)
    }

    /// WCAG 2.1 contrast ratio against another color (1.0 ... 21.0).
    func contrastRatio(against other: ParsedColor) -> Double {
        let l1 = max(wcagLuminance, other.wcagLuminance)
        let l2 = min(wcagLuminance, other.wcagLuminance)
        return (l1 + 0.05) / (l2 + 0.05)
    }

    var contrastAgainstWhite: Double {
        contrastRatio(against: ParsedColor(red: 1, green: 1, blue: 1, alpha: 1))
    }

    var contrastAgainstBlack: Double {
        contrastRatio(against: ParsedColor(red: 0, green: 0, blue: 0, alpha: 1))
    }

    /// Generates a 5-step tint/shade harmony strip around this color.
    var shadePalette: [ParsedColor] {
        [
            blended(toward: ParsedColor(red: 1, green: 1, blue: 1, alpha: 1), amount: 0.48),
            blended(toward: ParsedColor(red: 1, green: 1, blue: 1, alpha: 1), amount: 0.24),
            self,
            blended(toward: ParsedColor(red: 0, green: 0, blue: 0, alpha: 1), amount: 0.24),
            blended(toward: ParsedColor(red: 0, green: 0, blue: 0, alpha: 1), amount: 0.48)
        ]
    }

    func blended(toward target: ParsedColor, amount: Double) -> ParsedColor {
        let t = max(0, min(1, amount))
        return ParsedColor(
            red: red + (target.red - red) * t,
            green: green + (target.green - green) * t,
            blue: blue + (target.blue - blue) * t,
            alpha: alpha
        )
    }

    var swiftUIColor: Color {
        Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    var nsColor: NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }

    private final class ParseCacheBox: NSObject {
        let value: ParsedColor?
        init(_ value: ParsedColor?) { self.value = value }
    }

    private static let parseCache: NSCache<NSString, ParseCacheBox> = {
        let cache = NSCache<NSString, ParseCacheBox>()
        cache.countLimit = 256
        return cache
    }()

    static func parse(_ raw: String) -> ParsedColor? {
        guard !raw.isEmpty, raw.utf8.count <= 64 else { return nil }
        let key = raw as NSString
        if let cached = parseCache.object(forKey: key) {
            return cached.value
        }
        let parsed = parseUncached(raw)
        parseCache.setObject(ParseCacheBox(parsed), forKey: key)
        return parsed
    }

    /// CSS alpha token: `0.5` or `50%`. Returns nil for anything else (so `rgba(255,0,0,abc)` is rejected
    /// instead of silently becoming opaque).
    private static func parseCSSAlpha(_ token: String) -> Double? {
        if token.hasSuffix("%") {
            return Double(token.dropLast()).map { $0 / 100.0 }
        }
        return Double(token)
    }

    private static func parseUncached(_ raw: String) -> ParsedColor? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 48 else { return nil }

        // 1. Hex format: #RGB, #RGBA, #RRGGBB, #RRGGBBAA, or 0xRRGGBB / 0xAARRGGBB
        let is0x = trimmed.range(of: "0x", options: [.caseInsensitive, .anchored]) != nil
        if trimmed.hasPrefix("#") || is0x {
            let hex = String(trimmed.dropFirst(is0x ? 2 : 1))
            guard hex.allSatisfy({ $0.isHexDigit }) else { return nil }
            switch hex.count {
            case 3 where !is0x:
                let chars = Array(hex)
                guard let r = Int(String([chars[0], chars[0]]), radix: 16),
                      let g = Int(String([chars[1], chars[1]]), radix: 16),
                      let b = Int(String([chars[2], chars[2]]), radix: 16) else { return nil }
                return ParsedColor(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255, alpha: 1)
            case 4 where !is0x:
                let chars = Array(hex)
                guard let r = Int(String([chars[0], chars[0]]), radix: 16),
                      let g = Int(String([chars[1], chars[1]]), radix: 16),
                      let b = Int(String([chars[2], chars[2]]), radix: 16),
                      let a = Int(String([chars[3], chars[3]]), radix: 16) else { return nil }
                return ParsedColor(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255, alpha: Double(a) / 255)
            case 6:
                guard let value = UInt64(hex, radix: 16) else { return nil }
                let r = Double((value & 0xFF0000) >> 16) / 255.0
                let g = Double((value & 0x00FF00) >> 8) / 255.0
                let b = Double(value & 0x0000FF) / 255.0
                return ParsedColor(red: r, green: g, blue: b, alpha: 1)
            case 8:
                guard let value = UInt64(hex, radix: 16) else { return nil }
                if is0x {
                    // 0xAARRGGBB (Android / Flutter / ARGB standard)
                    let a = Double((value & 0xFF000000) >> 24) / 255.0
                    let r = Double((value & 0x00FF0000) >> 16) / 255.0
                    let g = Double((value & 0x0000FF00) >> 8) / 255.0
                    let b = Double(value & 0x000000FF) / 255.0
                    return ParsedColor(red: r, green: g, blue: b, alpha: a)
                }
                let r = Double((value & 0xFF000000) >> 24) / 255.0
                let g = Double((value & 0x00FF0000) >> 16) / 255.0
                let b = Double((value & 0x0000FF00) >> 8) / 255.0
                let a = Double(value & 0x000000FF) / 255.0
                return ParsedColor(red: r, green: g, blue: b, alpha: a)
            default:
                return nil
            }
        }

        // 2. rgb(...) / rgba(...)
        let lower = trimmed.lowercased()
        if (lower.hasPrefix("rgb(") || lower.hasPrefix("rgba(")) && lower.hasSuffix(")") {
            let inner = lower
                .replacingOccurrences(of: "rgba(", with: "")
                .replacingOccurrences(of: "rgb(", with: "")
                .dropLast()
            let parts = inner
                .replacingOccurrences(of: "/", with: ",")
                .split(whereSeparator: { $0 == "," || $0 == " " })
                .map { String($0).trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            guard parts.count == 3 || parts.count == 4,
                  let r = Double(parts[0]),
                  let g = Double(parts[1]),
                  let b = Double(parts[2]),
                  r >= 0, r <= 255, g >= 0, g <= 255, b >= 0, b <= 255 else { return nil }
            guard let a = parts.count == 4 ? parseCSSAlpha(parts[3]) : 1.0,
                  a >= 0, a <= 1 else { return nil }
            return ParsedColor(red: r / 255.0, green: g / 255.0, blue: b / 255.0, alpha: a)
        }

        // 3. hsl(...) / hsla(...)
        if (lower.hasPrefix("hsl(") || lower.hasPrefix("hsla(")) && lower.hasSuffix(")") {
            let inner = lower
                .replacingOccurrences(of: "hsla(", with: "")
                .replacingOccurrences(of: "hsl(", with: "")
                .dropLast()
            let parts = inner
                .replacingOccurrences(of: "deg", with: "")
                .replacingOccurrences(of: "°", with: "")
                .replacingOccurrences(of: "/", with: ",")
                .split(whereSeparator: { $0 == "," || $0 == " " })
                .map { String($0).trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            // `%` is stripped from saturation/lightness only; alpha keeps it so "50%" means 0.5.
            let stripPercent: (String) -> String = { $0.hasSuffix("%") ? String($0.dropLast()) : $0 }
            guard parts.count == 3 || parts.count == 4,
                  let hRaw = Double(parts[0]),
                  let sRaw = Double(stripPercent(parts[1])),
                  let lRaw = Double(stripPercent(parts[2])),
                  sRaw >= 0, sRaw <= 100, lRaw >= 0, lRaw <= 100 else { return nil }
            guard let a = parts.count == 4 ? parseCSSAlpha(parts[3]) : 1.0,
                  a >= 0, a <= 1 else { return nil }

            let h = ((hRaw.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360)
            let s = sRaw / 100.0
            let l = lRaw / 100.0
            let c = (1.0 - abs(2.0 * l - 1.0)) * s
            let x = c * (1.0 - abs((h / 60.0).truncatingRemainder(dividingBy: 2.0) - 1.0))
            let m = l - c / 2.0

            let (r1, g1, b1): (Double, Double, Double)
            switch h {
            case 0..<60: (r1, g1, b1) = (c, x, 0)
            case 60..<120: (r1, g1, b1) = (x, c, 0)
            case 120..<180: (r1, g1, b1) = (0, c, x)
            case 180..<240: (r1, g1, b1) = (0, x, c)
            case 240..<300: (r1, g1, b1) = (x, 0, c)
            default: (r1, g1, b1) = (c, 0, x)
            }
            return ParsedColor(red: r1 + m, green: g1 + m, blue: b1 + m, alpha: a)
        }

        // 4. oklch(L% C H [/ alpha]) or oklch(L C H)
        if lower.hasPrefix("oklch(") && lower.hasSuffix(")") {
            let inner = lower.dropFirst(6).dropLast()
            let parts = inner
                .replacingOccurrences(of: "deg", with: "")
                .replacingOccurrences(of: "°", with: "")
                .replacingOccurrences(of: "/", with: " ")
                .replacingOccurrences(of: ",", with: " ")
                .split(whereSeparator: { $0.isWhitespace })
                .map(String.init)
            guard parts.count == 3 || parts.count == 4 else { return nil }
            let lToken = parts[0]
            let isPercentL = lToken.hasSuffix("%")
            guard let lNum = Double(isPercentL ? String(lToken.dropLast()) : lToken),
                  let chroma = Double(parts[1]),
                  let hueDeg = Double(parts[2]),
                  chroma >= 0, chroma <= 0.5 else { return nil }
            let okL = isPercentL ? (lNum / 100.0) : lNum
            guard okL >= 0, okL <= 1 else { return nil }
            let alpha: Double
            if parts.count == 4 {
                let aTok = parts[3]
                if aTok.hasSuffix("%"), let p = Double(aTok.dropLast()) {
                    alpha = p / 100.0
                } else if let v = Double(aTok) {
                    alpha = v
                } else {
                    return nil
                }
            } else {
                alpha = 1.0
            }
            guard alpha >= 0, alpha <= 1 else { return nil }

            let rad = hueDeg * .pi / 180.0
            let okA = chroma * cos(rad)
            let okB = chroma * sin(rad)

            let l_ = okL + 0.3963377774 * okA + 0.2158037573 * okB
            let m_ = okL - 0.1055613458 * okA - 0.0638541728 * okB
            let s_ = okL - 0.0894841775 * okA - 1.2914855480 * okB

            let l = l_ * l_ * l_
            let m = m_ * m_ * m_
            let s = s_ * s_ * s_

            let linR = +4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
            let linG = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
            let linB = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s

            func fromLinear(_ c: Double) -> Double {
                let clamped = max(0, min(1, c))
                return clamped <= 0.0031308 ? (12.92 * clamped) : (1.055 * pow(clamped, 1.0 / 2.4) - 0.055)
            }
            return ParsedColor(
                red: fromLinear(linR),
                green: fromLinear(linG),
                blue: fromLinear(linB),
                alpha: alpha
            )
        }

        return nil
    }
}

extension Color {
    init?(hex: String) {
        guard let parsed = ParsedColor.parse(hex) else { return nil }
        self = parsed.swiftUIColor
    }
}
