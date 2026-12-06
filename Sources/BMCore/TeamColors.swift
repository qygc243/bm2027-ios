import Foundation

public enum TeamColorMode: Sendable {
    case dark
    case light
}

public struct TeamColorRGB: Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public var hex: String {
        let red = Int((red * 255).rounded())
        let green = Int((green * 255).rounded())
        let blue = Int((blue * 255).rounded())
        return String(format: "%02X%02X%02X", red, green, blue)
    }

    fileprivate init(red: Int, green: Int, blue: Int) {
        self.red = Double(red) / 255
        self.green = Double(green) / 255
        self.blue = Double(blue) / 255
    }
}

public enum TeamColors {
    public static let originalHexByCode: [String: String] = [
        "MINT": "ADF4C3",
        "ATL": "FF5F76",
        "BOS": "3EAC33",
        "BKN": "3C4856",
        "CHA": "0099B3",
        "CHI": "F90608",
        "CLE": "66171A",
        "DAL": "1D3FDF",
        "DEN": "103B6E",
        "DET": "DB0831",
        "GSW": "0039AC",
        "HOU": "930C09",
        "IND": "000B5B",
        "LAC": "899AAC",
        "LAL": "601A97",
        "MEM": "7A98CE",
        "MIA": "FF4080",
        "MIL": "1E4324",
        "MIN": "0F6596",
        "NOP": "0C0A91",
        "NYK": "FC5C0E",
        "OKC": "1B6FC7",
        "ORL": "5456FE",
        "PHI": "17A4F6",
        "PHX": "CA4C0F",
        "POR": "1F0005",
        "SAC": "9A5ACC",
        "SAS": "0F394F",
        "TOR": "B80034",
        "UTA": "387347",
        "WAS": "7582A2"
    ]

    public static func originalHex(for code: String) -> String {
        originalHexByCode[code.uppercased()] ?? originalHexByCode["MINT"]!
    }

    public static func adjusted(for code: String, mode: TeamColorMode) -> TeamColorRGB {
        let original = components(for: originalHex(for: code))
        var hls = rgbToHLS(original)

        switch mode {
        case .dark:
            if hls.saturation > 0.25 {
                hls.saturation = min(hls.saturation, 0.85)
            }
            while contrast(hlsToRGB(hls), against: RGB(red: 26 / 255, green: 33 / 255, blue: 36 / 255)) < 6,
                  hls.lightness < 0.95 {
                hls.lightness += 0.005
            }
        case .light:
            hls.lightness = max(hls.lightness, 0.26)
            while (contrast(hlsToRGB(hls), against: RGB(red: 247 / 255, green: 249 / 255, blue: 248 / 255)) < 4.8
                || contrast(hlsToRGB(hls), against: RGB(red: 232 / 255, green: 236 / 255, blue: 234 / 255)) < 4.5),
                  hls.lightness > 0.05 {
                hls.lightness -= 0.005
            }
        }

        let color = hlsToRGB(hls)
        return TeamColorRGB(
            red: (color.red * 255).roundedInt,
            green: (color.green * 255).roundedInt,
            blue: (color.blue * 255).roundedInt
        )
    }

    public static func adjustedHex(for code: String, mode: TeamColorMode) -> String {
        adjusted(for: code, mode: mode).hex
    }

    public static func areTooClose(_ first: String, _ second: String, mode: TeamColorMode) -> Bool {
        let firstColor = adjusted(for: first, mode: mode)
        let secondColor = adjusted(for: second, mode: mode)
        let red = firstColor.red - secondColor.red
        let green = firstColor.green - secondColor.green
        let blue = firstColor.blue - secondColor.blue
        return (red * red + green * green + blue * blue).squareRoot() < 0.12
    }

    private struct RGB {
        let red: Double
        let green: Double
        let blue: Double
    }

    private struct HLS {
        let hue: Double
        var lightness: Double
        var saturation: Double
    }

    private static func components(for hex: String) -> RGB {
        let red = Double(Int(hex.prefix(2), radix: 16) ?? 0) / 255
        let green = Double(Int(hex.dropFirst(2).prefix(2), radix: 16) ?? 0) / 255
        let blue = Double(Int(hex.dropFirst(4).prefix(2), radix: 16) ?? 0) / 255
        return RGB(red: red, green: green, blue: blue)
    }

    private static func rgbToHLS(_ rgb: RGB) -> HLS {
        let maximum = max(rgb.red, rgb.green, rgb.blue)
        let minimum = min(rgb.red, rgb.green, rgb.blue)
        let lightness = (minimum + maximum) / 2
        guard minimum != maximum else {
            return HLS(hue: 0, lightness: lightness, saturation: 0)
        }

        let difference = maximum - minimum
        let saturation = lightness <= 0.5
            ? difference / (maximum + minimum)
            : difference / (2 - maximum - minimum)
        let red = (maximum - rgb.red) / difference
        let green = (maximum - rgb.green) / difference
        let blue = (maximum - rgb.blue) / difference
        let hue: Double
        if rgb.red == maximum {
            hue = blue - green
        } else if rgb.green == maximum {
            hue = 2 + red - blue
        } else {
            hue = 4 + green - red
        }
        let wrappedHue = (hue / 6).truncatingRemainder(dividingBy: 1)
        return HLS(hue: wrappedHue < 0 ? wrappedHue + 1 : wrappedHue,
                   lightness: lightness, saturation: saturation)
    }

    private static func hlsToRGB(_ hls: HLS) -> RGB {
        guard hls.saturation > 0 else {
            return RGB(red: hls.lightness, green: hls.lightness, blue: hls.lightness)
        }

        let second = hls.lightness <= 0.5
            ? hls.lightness * (1 + hls.saturation)
            : hls.lightness + hls.saturation - hls.lightness * hls.saturation
        let first = 2 * hls.lightness - second
        return RGB(
            red: hueToRGB(first, second, hls.hue + 1.0 / 3),
            green: hueToRGB(first, second, hls.hue),
            blue: hueToRGB(first, second, hls.hue - 1.0 / 3)
        )
    }

    private static func hueToRGB(_ first: Double, _ second: Double, _ input: Double) -> Double {
        var hue = input
        if hue < 0 { hue += 1 }
        if hue > 1 { hue -= 1 }
        if 6 * hue < 1 { return first + (second - first) * 6 * hue }
        if 2 * hue < 1 { return second }
        if 3 * hue < 2 { return first + (second - first) * (2.0 / 3 - hue) * 6 }
        return first
    }

    private static func contrast(_ color: RGB, against background: RGB) -> Double {
        let foregroundLuminance = luminance(color)
        let backgroundLuminance = luminance(background)
        return (max(foregroundLuminance, backgroundLuminance) + 0.05)
            / (min(foregroundLuminance, backgroundLuminance) + 0.05)
    }

    private static func luminance(_ color: RGB) -> Double {
        func linearize(_ value: Double) -> Double {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearize(color.red)
            + 0.7152 * linearize(color.green)
            + 0.0722 * linearize(color.blue)
    }
}

private extension Double {
    var roundedInt: Int { Int(rounded()) }
}
