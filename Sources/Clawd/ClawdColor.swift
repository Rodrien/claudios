import CoreImage
import Foundation

/// A session's colour: Clawd's own orange turned to another hue, and for the
/// later slots made deeper, paler or greyer too, so sixteen sessions can run
/// side by side without two looking alike. Applied as Core Image filters on
/// the sprite (never on what Clawd wears), and on the menu's dots.
struct ClawdColor: Equatable {
    /// CIHueAdjust angle, radians.
    var hue: CGFloat
    /// CIColorControls saturation (1 = as drawn, 0 = grey).
    var saturation: CGFloat = 1
    /// CIColorControls brightness (0 = as drawn).
    var brightness: CGFloat = 0
    /// What to call it, for the logs and tests.
    var name: String

    /// One colour per slot. The first eight are hue turns (the original
    /// palette, in its order, so existing sessions keep their colours); the
    /// next eight fill the hues those miss (deep blue, red, green) and add
    /// tones a hue turn can't make (silver, charcoal, pastels, dark gold).
    /// Neighbouring slots differ a lot, because sessions take the lowest
    /// free slot.
    static let palette: [ClawdColor] = [
        ClawdColor(hue: 0, name: "orange"),
        ClawdColor(hue: 2.4, name: "teal"),
        ClawdColor(hue: -2.0, name: "purple"),
        ClawdColor(hue: 1.2, name: "lime"),
        ClawdColor(hue: -0.9, name: "pink"),
        ClawdColor(hue: 3.1, name: "sky"),
        ClawdColor(hue: 0.6, name: "yellow"),
        ClawdColor(hue: -1.4, name: "magenta"),
        ClawdColor(hue: -2.75, saturation: 1.35, brightness: -0.08, name: "blue"),
        ClawdColor(hue: -0.2, saturation: 1.9, brightness: -0.1, name: "red"),
        ClawdColor(hue: 1.75, saturation: 1.2, brightness: -0.06, name: "green"),
        ClawdColor(hue: 0, saturation: 0, brightness: 0.04, name: "silver"),
        ClawdColor(hue: 0, saturation: 0, brightness: -0.3, name: "charcoal"),
        ClawdColor(hue: 2.35, saturation: 0.5, brightness: 0.06, name: "mint"),
        ClawdColor(hue: -1.8, saturation: 0.55, brightness: 0.06, name: "lavender"),
        ClawdColor(hue: 0.42, saturation: 1.2, brightness: -0.16, name: "gold"),
    ]

    /// The colour for a session's slot; slots past the palette wrap around.
    static func forSlot(_ slot: Int) -> ClawdColor {
        palette[((slot % palette.count) + palette.count) % palette.count]
    }

    /// Leaves the sprite as drawn.
    var isOriginal: Bool { hue == 0 && saturation == 1 && brightness == 0 }

    /// The filters that turn Clawd's orange into this colour, in order; empty
    /// for the original.
    func filters() -> [CIFilter] {
        var filters: [CIFilter] = []
        if hue != 0, let filter = CIFilter(name: "CIHueAdjust") {
            filter.setValue(hue, forKey: kCIInputAngleKey)
            filters.append(filter)
        }
        if saturation != 1 || brightness != 0, let filter = CIFilter(name: "CIColorControls") {
            filter.setValue(saturation, forKey: kCIInputSaturationKey)
            filter.setValue(brightness, forKey: kCIInputBrightnessKey)
            filter.setValue(1, forKey: kCIInputContrastKey)
            filters.append(filter)
        }
        return filters
    }

    /// `image` in this colour.
    func apply(to image: CIImage) -> CIImage {
        filters().reduce(image) { input, filter in
            filter.setValue(input, forKey: kCIInputImageKey)
            return filter.outputImage ?? input
        }
    }
}
