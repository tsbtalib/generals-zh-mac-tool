import SwiftUI

// Classic 3 (Assets/DESIGN-STUDY.md): Classic shapes on a still aurora, fixed frosted bars, nothing moving.

enum C3 {
    static let base = Color(hex: 0x07080C)
    static let text = Color(hex: 0xF5F5F7)
    static let secondary = Color(hex: 0xA4A6B0)
    static let surface = Color.white.opacity(0.15)
    static let raised = Color.white.opacity(0.25)
    static let line = Color.white.opacity(0.18)
    // brand colours (UI-UX)
    static let accent = Color(hex: 0x599EF2)
    static let violet = Color(hex: 0xBA9EFF)
    static let teal = Color(hex: 0x5CD4BA)
    static let amber = Color(hex: 0xFFC26E)
    static let red = Color(hex: 0xFF453A)
    static let orange = Color(hex: 0xFF9500)
    static let pink = Color(hex: 0xFF375F)

    static let palettes: [(String, [Color])] = [
        ("Aurora", [Color(hex: 0x6C8CFF), Color(hex: 0xC59BFF), Color(hex: 0x5FE3C8)]),
        ("Blue & Red", [Color(hex: 0x7FA6FF), Color(hex: 0xFF8E9E), Color(hex: 0xB59CFF)]),
        ("Ocean", [Color(hex: 0x00B4D8), Color(hex: 0x2F6BFF), Color(hex: 0x48E5B0)]),
        ("Rose Gold", [Color(hex: 0xFF8FA3), Color(hex: 0xFFB86B), Color(hex: 0xD49BFF)]),
        ("Ice", [Color(hex: 0x8FB2FF), Color(hex: 0xCFE0FF), Color(hex: 0x6FC3E0)]),
    ]
    /// Auto: 05 Ice · 09 Ocean · 13 Aurora · 17 Rose Gold · 20 Blue & Red
    static func autoPalette(_ d: Date = Date()) -> Int {
        switch Calendar.current.component(.hour, from: d) {
        case 5..<9: return 4
        case 9..<13: return 2
        case 13..<17: return 0
        case 17..<20: return 3
        default: return 1
        }
    }
    /// fixed "frosted-looking" bar colour: #121626 blended 10 % with the tint, alpha 0.94
    static func bar(_ tint: Color) -> Color { Color(hex: 0x121626).mix(tint, 0.10).opacity(0.94) }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }
    func mix(_ other: Color, _ t: Double) -> Color {
        let a = NSColor(self).usingColorSpace(.sRGB) ?? .black, b = NSColor(other).usingColorSpace(.sRGB) ?? .black
        return Color(red: a.redComponent + (b.redComponent - a.redComponent) * t,
                     green: a.greenComponent + (b.greenComponent - a.greenComponent) * t,
                     blue: a.blueComponent + (b.blueComponent - a.blueComponent) * t)
    }
}

/// Aurora blobs painted once, never moved.
struct StillAurora: View {
    let colors: [Color]
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                C3.base
                blob(colors[0], 0.55).frame(width: w * 0.9, height: w * 0.9).position(x: w * 0.12, y: h * 0.05)
                blob(colors[1], 0.42).frame(width: w * 0.8, height: w * 0.8).position(x: w * 0.92, y: h * 0.22)
                blob(colors[2], 0.30).frame(width: w * 0.75, height: w * 0.75).position(x: w * 0.45, y: h * 0.78)
                LinearGradient(colors: [.clear, C3.base.opacity(0.55)], startPoint: .center, endPoint: .bottom)
            }
            .drawingGroup()
        }
        .ignoresSafeArea()
    }
    private func blob(_ c: Color, _ a: Double) -> some View {
        Circle().fill(RadialGradient(colors: [c.opacity(a), c.opacity(0)], center: .center, startRadius: 0, endRadius: 380)).blur(radius: 40)
    }
}

/// Square icon tile: white glyph on the colour's soft top-down gradient.
struct IconTile: View {
    let symbol: String, color: Color
    var size: CGFloat = 34
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
            .fill(LinearGradient(colors: [color.mix(.white, 0.12), color], startPoint: .top, endPoint: .bottom))
            .frame(width: size, height: size)
            .overlay(Image(systemName: symbol).font(.system(size: size * 0.5, weight: .semibold)).foregroundStyle(.white))
    }
}

/// Card2: radius 22, padding 14, frosted white gradient, 1 px line border.
struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(LinearGradient(colors: [.white.opacity(0.17), .white.opacity(0.07)], startPoint: .top, endPoint: .bottom)))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(C3.line))
    }
}

/// Collapsible Classic section: tile 34 + title + subtitle + chevron that turns when open.
struct Fold<Content: View>: View {
    let symbol: String, color: Color, title: String
    var subtitle: String? = nil
    var trailing: String? = nil
    @State var open: Bool
    let content: () -> Content

    init(_ title: String, _ symbol: String, _ color: Color, subtitle: String? = nil, trailing: String? = nil,
         open: Bool = false, @ViewBuilder content: @escaping () -> Content) {
        self.title = title; self.symbol = symbol; self.color = color
        self.subtitle = subtitle; self.trailing = trailing
        _open = State(initialValue: open); self.content = content
    }

    var body: some View {
        Card {
            Button { withAnimation(.easeOut(duration: 0.22)) { open.toggle() } } label: {
                HStack(spacing: 12) {
                    IconTile(symbol: symbol, color: color)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.system(size: 16.5, weight: .bold)).foregroundStyle(C3.text)
                        if let subtitle { Text(subtitle).font(.system(size: 13)).foregroundStyle(C3.secondary).lineLimit(1) }
                    }
                    Spacer()
                    if let trailing { Text(trailing).font(.system(size: 13, weight: .semibold)).foregroundStyle(C3.secondary) }
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(C3.secondary)
                        .rotationEffect(.degrees(open ? 90 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                Divider().overlay(C3.line)
                content()
            }
        }
    }
}

/// Classic segmented switch: box track (radius 16), grey picked pill (radius 12).
struct Segmented<T: Hashable>: View {
    let items: [(T, String)]
    @Binding var value: T
    var body: some View {
        HStack(spacing: 2) {
            ForEach(items.indices, id: \.self) { i in
                let item = items[i], on = item.0 == value
                Button { withAnimation(.easeOut(duration: 0.25)) { value = item.0 } } label: {
                    Text(item.1)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(on ? C3.text : C3.secondary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: 38, maxHeight: 38)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(on ? C3.raised : Color.clear)
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(on ? C3.text.opacity(0.06) : .clear))
                                .shadow(color: .black.opacity(on ? 0.25 : 0), radius: 8, y: 2)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(C3.surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(C3.line))
    }
}

/// Buttons: primary = colour gradient with black text; tinted = colour text on colour 14 %.
struct PrimaryButton: View {
    let title: String, symbol: String
    var color: Color = C3.accent
    var busy = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if busy { ProgressView().controlSize(.small).tint(.black) } else { Image(systemName: symbol) }
                Text(title)
            }
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.black)
            .padding(.horizontal, 18).frame(height: 40)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(LinearGradient(colors: [color.mix(.white, 0.15), color], startPoint: .top, endPoint: .bottom)))
        }
        .buttonStyle(PressStyle())
        .disabled(busy)
    }
}

struct TintButton: View {
    let title: String, symbol: String
    var color: Color = C3.accent
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(color)
                .padding(.horizontal, 14).frame(height: 36)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(color.opacity(0.14)))
        }
        .buttonStyle(PressStyle())
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.45), value: configuration.isPressed)
    }
}

/// Small status pill.
struct Pill: View {
    let text: String
    var color: Color = C3.teal
    var body: some View {
        Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(color)
            .padding(.horizontal, 10).frame(height: 24)
            .background(Capsule().fill(color.opacity(0.14)))
    }
}

/// One-line row: label on the left, value on the right.
struct InfoLine: View {
    let label: String, value: String
    var color: Color = C3.text
    var body: some View {
        HStack {
            Text(label).foregroundStyle(C3.secondary)
            Spacer()
            Text(value).fontWeight(.semibold).foregroundStyle(color)
        }
        .font(.system(size: 14))
    }
}

/// Page header: large title + one-line subtitle.
struct PageHeader: View {
    let title: String, subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 30, weight: .bold)).foregroundStyle(C3.text)
            Text(subtitle).font(.system(size: 14)).foregroundStyle(C3.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Footer note under a card.
struct Note: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 12.5)).foregroundStyle(C3.secondary).fixedSize(horizontal: false, vertical: true)
    }
}
