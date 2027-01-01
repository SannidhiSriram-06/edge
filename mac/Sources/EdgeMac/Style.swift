import SwiftUI

private func rgb(_ v: UInt32) -> NSColor {
  NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
}
private func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
  Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? rgb(dark) : rgb(light) })
}

let paper = adaptive(0xFFFFFF, 0x000000)
let wash = adaptive(0xF6F6F6, 0x0C0C0C)
let ink = adaptive(0x0A0A0A, 0xF2F2F2)
let line = adaptive(0xD9D9D9, 0x2B2B2B)
let quiet = adaptive(0x5C5C5C, 0x9B9B9B)
let signal = adaptive(0x00674F, 0x3EE6A8)
let onSignal = adaptive(0xFFFFFF, 0x000000)

func serif(_ size: CGFloat, italic: Bool = false) -> Font {
  let font = Font.custom("Newsreader 16pt", size: size)
  return italic ? font.italic() : font
}
func mono(_ size: CGFloat) -> Font { .system(size: size, design: .monospaced) }
func gb(_ bytes: Double) -> String { bytes >= 1e9 ? String(format: bytes >= 1e11 ? "%.0f GB" : "%.2f GB", bytes / 1e9) : String(format: "%.0f MB", bytes / 1e6) }

struct Outlined: ButtonStyle {
  var filled = false
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.system(size: 13, weight: filled ? .bold : .semibold))
      .padding(.horizontal, 18).frame(minWidth: 100, minHeight: 44)
      .foregroundStyle(filled ? onSignal : ink)
      .background(RoundedRectangle(cornerRadius: 8).fill(filled ? signal : paper))
      .overlay(RoundedRectangle(cornerRadius: 8).stroke(filled ? signal : ink))
      .opacity(configuration.isPressed ? 0.7 : 1).contentShape(Rectangle())
  }
}

struct Eyebrow: View {
  let text: String
  var body: some View { Text(text.uppercased()).font(mono(11)).tracking(1.76).foregroundStyle(quiet) }
}

func ellipse(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ degrees: CGFloat) -> Path {
  Path(ellipseIn: CGRect(x: -rx, y: -ry, width: 2 * rx, height: 2 * ry))
    .applying(CGAffineTransform(translationX: cx, y: cy).rotated(by: degrees * .pi / 180))
}
func segment(_ a: CGPoint, _ b: CGPoint) -> Path { Path { $0.move(to: a); $0.addLine(to: b) } }

struct Logo: View {
  var body: some View {
    Canvas { g, _ in
      var path = segment(CGPoint(x: 52, y: 4), CGPoint(x: 48, y: 96))
      path.addPath(ellipse(52, 35, 32, 13, -24))
      path.addPath(ellipse(48, 65, 36, 14, -24))
      g.stroke(path.applying(CGAffineTransform(scaleX: 0.34, y: 0.34)), with: .color(signal), lineWidth: 1.2)
    }.frame(width: 34, height: 34)
  }
}

/// The orbit drawing behind a page: large on the home screen, a corner mark elsewhere.
struct Backdrop: View {
  let home: Bool
  var body: some View {
    Canvas { g, size in
      let solid = StrokeStyle(lineWidth: 1), dashed = StrokeStyle(lineWidth: 1, dash: [2, 7])
      func draw(_ path: Path, _ style: StrokeStyle) { g.stroke(path, with: .color(signal), style: style) }
      if home {
        let dx = (size.width - 1048) / 2
        draw(ellipse(524 + dx, 300, 500, 170, -18), solid); draw(ellipse(524 + dx, 300, 486, 158, -17), solid)
        draw(ellipse(524 + dx, 420, 520, 185, -18), solid); draw(ellipse(524 + dx, 300, 250, 250, 0), dashed)
        draw(segment(CGPoint(x: 536 + dx, y: 0), CGPoint(x: 512 + dx, y: size.height)), solid)
        draw(segment(CGPoint(x: 0, y: 300), CGPoint(x: size.width, y: 300)), dashed)
      } else {
        let dx = size.width - 1048
        draw(ellipse(960 + dx, 40, 300, 96, -22), solid); draw(ellipse(960 + dx, 40, 286, 86, -21), solid)
        draw(ellipse(960 + dx, 40, 150, 150, 0), dashed)
        draw(segment(CGPoint(x: 968 + dx, y: 0), CGPoint(x: 952 + dx, y: 220)), solid)
      }
    }.opacity(home ? 0.22 : 0.12).allowsHitTesting(false)
  }
}

/// Memory drawn to scale: what is in use now, then what the chosen model would add.
struct Bar: View {
  let used: Double
  var added = 0.0
  var height: CGFloat = 10
  var body: some View {
    let first = min(max(used, 0), 1), second = min(max(added, 0), 1 - first)
    GeometryReader { geo in
      HStack(spacing: 0) {
        signal.frame(width: geo.size.width * first)
        signal.opacity(0.4).frame(width: geo.size.width * second)
        Canvas { g, size in
          var x = -size.height
          while x < size.width { g.stroke(segment(CGPoint(x: x, y: 0), CGPoint(x: x + size.height, y: size.height)), with: .color(line), lineWidth: 1); x += 10 }
        }.clipped()
      }
    }.frame(height: height).overlay(Rectangle().stroke(ink, lineWidth: 1))
  }
}
