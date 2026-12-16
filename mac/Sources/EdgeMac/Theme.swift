import CoreText
import SwiftUI

/// The design's palette: warm paper in light, warm charcoal in dark, one clay accent.
enum Palette {
    private static func rgb(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: Double(hex >> 16 & 0xff) / 255, green: Double(hex >> 8 & 0xff) / 255, blue: Double(hex & 0xff) / 255, alpha: 1)
    }
    private static func pair(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? rgb(dark) : rgb(light) })
    }
    static let page = pair(0xFAF9F5, 0x262624)
    static let side = pair(0xF0EEE6, 0x1F1E1D)
    static let line = pair(0xE3DFD3, 0x3E3D3A)
    static let card = pair(0xFFFEFB, 0x30302E)
    static let edge = pair(0xD3CEBF, 0x52504B)
    static let inset = pair(0xF0EEE6, 0x2A2A28)
    static let chosen = pair(0xEBE8DE, 0x3A3936)
    static let code = pair(0xF5F3EC, 0x222220)
    static let text = pair(0x141413, 0xFAF9F5)
    static let soft = pair(0x5E5D59, 0xBDBBB0)
    static let faint = pair(0x6B6A64, 0xA3A196)
    /// The one colour that marks what can be acted on, in the chosen accent.
    private static func accent(_ clay: (UInt32, UInt32), _ olive: (UInt32, UInt32), _ fig: (UInt32, UInt32)) -> Color {
        let pick = switch UserDefaults.standard.string(forKey: "accent") { case "Olive": olive; case "Fig": fig; default: clay }
        return pair(pick.0, pick.1)
    }
    static var clay: Color { accent((0xD97757, 0xD97757), (0x788C5D, 0x9DB57F), (0xC46686, 0xD98CA8)) }
    static var claySoft: Color { accent((0xF6E3DA, 0x43302A), (0xE4EADA, 0x3A4030), (0xF3DEE5, 0x422D35)) }
    static var clayText: Color { accent((0xA8472A, 0xE8957A), (0x55673F, 0xB5C99A), (0x96405F, 0xE3A3BA)) }
    static let sage = pair(0x788C5D, 0x9DB57F)
    static let sageSoft = pair(0xE4EADA, 0x3A4030)
    static let sageText = pair(0x55673F, 0xB5C99A)
    static let amber = pair(0x8A5A2B, 0xE0B27A)
    static let other = pair(0xCDBFA8, 0x6B6556)
    static let onClay = pair(0x141413, 0x141413)
}

extension Font {
    static func serif(_ size: CGFloat, italic: Bool = false) -> Font { .custom(italic ? "InstrumentSerif-Italic" : "InstrumentSerif-Regular", size: size) }
    static func sans(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .custom("Inter", size: size).weight(weight) }
    /// Transcript text, at the chosen chat text size.
    static func chat(_ size: CGFloat) -> Font { .sans(size * (UserDefaults.standard.object(forKey: "chatScale") as? Double ?? 1)) }
    static func mono(_ size: CGFloat) -> Font { .custom("Geist Mono", size: size) }
}

func registerFonts() {
    for url in Bundle.main.urls(forResourcesWithExtension: "woff2", subdirectory: nil) ?? [] {
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }
}

/// A squircle: the design's one corner shape.
func squircle(_ radius: CGFloat) -> RoundedRectangle { RoundedRectangle(cornerRadius: radius, style: .continuous) }

extension View {
    func surface(_ fill: Color, radius: CGFloat, border: Color = Palette.line) -> some View {
        background(fill, in: squircle(radius)).overlay(squircle(radius).strokeBorder(border))
    }
    func card(_ radius: CGFloat = 28) -> some View {
        surface(Palette.card, radius: radius).shadow(color: .black.opacity(0.07), radius: 14, y: 8)
    }
}

enum ButtonKind { case primary, secondary, ghost }

struct EdgeButton: ButtonStyle {
    var kind = ButtonKind.secondary
    var height: CGFloat = 40
    var square = false
    func makeBody(configuration: Configuration) -> some View {
        Dimmed(content: face(configuration), pressed: configuration.isPressed)
    }

    /// `isEnabled` is only readable from a view, not from the style itself.
    private struct Dimmed<Content: View>: View {
        @Environment(\.isEnabled) private var enabled
        let content: Content
        let pressed: Bool
        var body: some View { content.opacity(!enabled ? 0.4 : pressed ? 0.7 : 1) }
    }

    private func face(_ configuration: Configuration) -> some View {
        configuration.label
            .lineLimit(1).fixedSize()
            .font(.sans(height > 40 ? 14.5 : 13.5, kind == .primary ? .semibold : .medium))
            .foregroundStyle(kind == .primary ? Palette.onClay : Palette.text)
            .padding(.horizontal, square ? 0 : height > 36 ? 18 : 11)
            .frame(width: square ? height : nil, height: height)
            .background(kind == .primary ? Palette.clay : kind == .secondary ? Palette.card : .clear, in: squircle(height * 0.36))
            .overlay(squircle(height * 0.36).strokeBorder(kind == .secondary ? Palette.edge : .clear))
            .contentShape(squircle(height * 0.36))
    }
}

struct Pill: View {
    let text: String
    var icon: String?
    var dot: Color?
    var fill = Palette.inset
    var ink = Palette.soft
    var body: some View {
        HStack(spacing: 7) {
            if let dot { Circle().fill(dot).frame(width: 7, height: 7) }
            if let icon { Image(systemName: icon) }
            Text(text)
        }
        .font(.sans(12, .medium)).foregroundStyle(ink).lineLimit(1)
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(fill, in: squircle(11))
    }
}

struct Segmented: View {
    let options: [String]
    @Binding var choice: String
    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                Button { choice = option } label: {
                    Text(option == "AllTime" ? "All time" : option).font(.sans(13.5, choice == option ? .medium : .regular))
                        .foregroundStyle(choice == option ? Palette.text : Palette.soft)
                        .padding(.horizontal, 14).frame(height: 32)
                        .background(choice == option ? Palette.card : .clear, in: squircle(12))
                        .shadow(color: .black.opacity(choice == option ? 0.1 : 0), radius: 3, y: 1)
                        .contentShape(squircle(12))
                }.buttonStyle(.plain)
            }
        }
        .padding(4).surface(Palette.side, radius: 16)
    }
}

/// The page heading every screen but chat starts with.
struct PageTitle<Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.serif(46)).foregroundStyle(Palette.text)
                Text(subtitle).font(.sans(15)).foregroundStyle(Palette.soft)
            }
            Spacer()
            trailing.padding(.top, 6)
        }
    }
}

struct Logo: View {
    var size: CGFloat = 34
    var body: some View {
        Canvas { context, canvas in
            let unit = canvas.width / 32
            context.fill(Path(roundedRect: CGRect(origin: .zero, size: canvas), cornerRadius: 10.5 * unit, style: .continuous), with: .color(Palette.clay))
            var path = Path()
            let strokes: [(CGPoint, CGPoint)] = [(CGPoint(x: 11, y: 9.5), CGPoint(x: 11, y: 22.5)), (CGPoint(x: 11, y: 9.5), CGPoint(x: 21.5, y: 9.5)), (CGPoint(x: 11, y: 16), CGPoint(x: 19, y: 16)), (CGPoint(x: 11, y: 22.5), CGPoint(x: 21.5, y: 22.5))]
            for (from, to) in strokes {
                path.move(to: CGPoint(x: from.x * unit, y: from.y * unit)); path.addLine(to: CGPoint(x: to.x * unit, y: to.y * unit))
            }
            context.stroke(path, with: .color(Color(red: 0.98, green: 0.976, blue: 0.96)), style: StrokeStyle(lineWidth: 3.2 * unit, lineCap: .round))
        }
        .frame(width: size, height: size)
    }
}

/// Unified memory in use: the model's share in clay, everything else in oat.
struct MemoryBar: View {
    var model: Double = 0
    var used: Double
    var total: Double
    var height: CGFloat = 8
    var body: some View {
        GeometryReader { area in
            let width = area.size.width / max(total, 1)
            HStack(spacing: 2) {
                if model > 0 { Palette.clay.frame(width: width * model) }
                Spacer(minLength: 0)
                Palette.other.frame(width: width * max(used - model, 0))
            }
        }
        .padding(1).frame(height: height)
        .background(Palette.inset).clipShape(squircle(height / 2)).overlay(squircle(height / 2).strokeBorder(Palette.line))
    }
}

func systemMemory() -> (used: Double, total: Double) {
    var statistics = vm_statistics64()
    var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
    let result = withUnsafeMutablePointer(to: &statistics) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count) }
    }
    let total = Double(ProcessInfo.processInfo.physicalMemory)
    guard result == KERN_SUCCESS else { return (0, total) }
    let pages = Double(statistics.internal_page_count) - Double(statistics.purgeable_count) + Double(statistics.wire_count) + Double(statistics.compressor_page_count)
    return (pages * Double(sysconf(_SC_PAGESIZE)), total)
}

struct FitPill: View {
    let fit: Fit
    var body: some View {
        let colors: (Color, Color, Color) = switch fit {
        case .smooth: (Palette.sage, Palette.sageSoft, Palette.sageText)
        case .tight: (Palette.clay, Palette.claySoft, Palette.clayText)
        case .tooBig, .unsupported: (Palette.faint, Palette.inset, Palette.soft)
        }
        Pill(text: fit.label, dot: colors.0, fill: colors.1, ink: colors.2)
    }
}
