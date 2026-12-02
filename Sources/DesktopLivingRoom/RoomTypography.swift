import AppKit
import CoreText

struct RoomTypography {
    private(set) var clockFontName: String?
    static let clockColor = NSColor(calibratedRed: 0x74 / 255, green: 0x43 / 255, blue: 0x2e / 255, alpha: 1)

    mutating func loadClockFont(from url: URL) {
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
              let descriptor = descriptors.first else { return }
        clockFontName = CTFontCopyPostScriptName(CTFontCreateWithFontDescriptor(descriptor, 64, nil)) as String
    }

    func clockFont(size: CGFloat) -> NSFont {
        if let clockFontName, let font = NSFont(name: clockFontName, size: size) { return font }
        return .monospacedDigitSystemFont(ofSize: size, weight: .medium)
    }
}
