import AppKit
import SwiftUI
import StrilloCore

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }
}

extension Color {
    init(hex: UInt32, alpha: CGFloat = 1) { self.init(nsColor: NSColor(hex: hex, alpha: alpha)) }

    init(light: NSColor, dark: NSColor) {
        self.init(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light })
    }
}

enum Theme {
    // Notes keep their colors in dark mode, so their text doesn't change either.
    static let ink = Color(hex: 0x1f1014)
    static let red = Color(hex: 0xff5242)
    static let amber = Color(hex: 0xffb340)
    static let blue = Color(hex: 0x8fbdff)
    static let green = Color(hex: 0x86dba6)
    static let mouth = Color(hex: 0x33060d)

    static let surface = Color(light: .white, dark: NSColor(hex: 0x261a1f))
    static let text = Color(light: NSColor(hex: 0x1f1014), dark: NSColor(hex: 0xfbeeee))
    static let muted = Color(light: NSColor(hex: 0x645a5d), dark: NSColor(hex: 0xb9abaf))
    static let line = Color(light: NSColor(hex: 0, alpha: 0.12), dark: NSColor(hex: 0xffffff, alpha: 0.14))
    static let danger = Color(light: NSColor(hex: 0xc22415), dark: NSColor(hex: 0xff8f84))
    static let quiet = Color(light: NSColor(hex: 0xfbfbfb, alpha: 0.95), dark: NSColor(hex: 0x2c2d30, alpha: 0.95))
    static let quietText = Color(light: NSColor(hex: 0x3d3d3d), dark: NSColor(hex: 0xc9c9c9))
    static let quietMuted = Color(light: NSColor(hex: 0x6a6a6a), dark: NSColor(hex: 0xa2a2a2))

    static let ease = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.35)

    /// Bricolage Grotesque, a variable font, at any weight from 200 to 800.
    static func brand(_ size: CGFloat, _ weight: CGFloat) -> Font {
        let wght = 0x7767_6874, opsz = 0x6f70_737a
        let descriptor = CTFontDescriptorCreateWithAttributes([
            kCTFontNameAttribute: "BricolageGrotesque-96ptExtraBold",
            kCTFontVariationAttribute: [wght: weight, opsz: min(max(size, 12), 96)],
        ] as CFDictionary)
        return Font(CTFontCreateWithFontDescriptor(descriptor, size, nil))
    }
}

extension Urgency {
    var color: Color {
        switch self {
        case .calm: Theme.quiet
        case .today: Theme.blue
        case .soon: Theme.amber
        case .urgent: Theme.red
        }
    }
}

struct PillStyle: ButtonStyle {
    enum Kind { case primary, ink, white, outline, plain, danger }
    var kind: Kind = .plain
    var height: CGFloat = 44
    var size: CGFloat = 15
    var selected: Color?

    func makeBody(configuration: Configuration) -> some View {
        let filled = selected != nil || [.primary, .ink, .white].contains(kind)
        configuration.label
            .font(.system(size: size, weight: size > 20 ? .bold : .semibold))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, size > 20 ? 34 : height < 44 ? 16 : 20)
            .frame(minHeight: height)
            .foregroundStyle(foreground)
            .background(background, in: .capsule)
            .overlay { if kind == .outline, !filled { Capsule(style: .circular).inset(by: 1).stroke(lineWidth: 2) } }
            .contentShape(.capsule)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }

    private var foreground: AnyShapeStyle {
        if selected != nil { return AnyShapeStyle(Theme.ink) }
        return switch kind {
        case .primary: AnyShapeStyle(Theme.surface)
        case .ink: AnyShapeStyle(.white)
        case .white: AnyShapeStyle(Theme.ink)
        case .danger: AnyShapeStyle(Theme.danger)
        case .outline, .plain: AnyShapeStyle(.foreground)
        }
    }

    private var background: Color {
        if let selected { return selected }
        return switch kind {
        case .primary: Theme.text
        case .ink: Theme.ink
        case .white: .white
        default: .clear
        }
    }
}

extension ButtonStyle where Self == PillStyle {
    static func pill(_ kind: PillStyle.Kind = .plain, height: CGFloat = 44, size: CGFloat = 15) -> PillStyle {
        PillStyle(kind: kind, height: height, size: size)
    }

    static func chip(_ selected: Color? = nil) -> PillStyle { PillStyle(kind: .outline, height: 40, selected: selected) }
}

/// Lays its children out in rows, like words in a paragraph.
nonisolated struct Flow: Layout {
    var spacing: CGFloat = 10
    var centered = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(proposal.width ?? .infinity, subviews)
        return CGSize(width: rows.map(\.width).max() ?? 0, height: rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(bounds.width, subviews) {
            var x = bounds.minX + (centered ? (bounds.width - row.width) / 2 : 0)
            for i in row.items {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: .unspecified)
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private func rows(_ width: CGFloat, _ subviews: Subviews) -> [(items: [Int], width: CGFloat, height: CGFloat)] {
        var rows: [(items: [Int], width: CGFloat, height: CGFloat)] = []
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            if let last = rows.last, last.width + spacing + size.width <= width + 0.5 {
                rows[rows.count - 1] = (last.items + [i], last.width + spacing + size.width, max(last.height, size.height))
            } else {
                rows.append(([i], size.width, size.height))
            }
        }
        return rows
    }
}

/// How the app writes dates and the time that's left.
enum When {
    static func time(_ d: Date) -> String { d.formatted(date: .omitted, time: .shortened) }
    static func day(_ d: Date) -> String { d.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) }
    static func full(_ d: Date) -> String { "\(day(d)), \(time(d))" }

    static func span(_ seconds: TimeInterval) -> String {
        let m = Int((abs(seconds) / 60).rounded())
        let days = m / 1440, hours = m % 1440 / 60, minutes = m >= 1440 ? 0 : m % 60
        var parts: [String] = []
        if days > 0 { parts.append(String(localized: "\(days) d")) }
        if hours > 0 { parts.append(String(localized: "\(hours) h")) }
        if minutes > 0 { parts.append(String(localized: "\(minutes) min")) }
        return parts.isEmpty ? String(localized: "\(0) min") : parts.joined(separator: " ")
    }

    static func short(_ note: Note, _ now: Date) -> String? {
        guard let due = note.due else { return note.isJustANote ? String(localized: "Just a note") : nil }
        let left = due.timeIntervalSince(now)
        if left < 0 { return String(localized: "Late by \(span(left))") }
        return left < 86400 ? String(localized: "\(time(due)), \(span(left)) left") : full(due)
    }

    static func yell(_ note: Note, _ now: Date) -> String {
        guard let due = note.due else { return String(localized: "No time set") }
        let left = due.timeIntervalSince(now)
        return left < 0 ? String(localized: "Late by \(span(left))") : String(localized: "\(span(left)) left, due \(full(due))")
    }

    /// What Strillo will do about a note, in one sentence.
    static func plan(_ note: Note, _ schedule: YellSchedule, _ now: Date) -> String {
        if note.isJustANote { return String(localized: "Stays on screen and never interrupts you.") }
        guard let due = note.due else { return String(localized: "Stays on screen and interrupts you once a day.") }
        let planned = schedule.planned(for: note).filter { $0 > now }
        guard !planned.isEmpty else { return String(localized: "Yells every 10 minutes until you act.") }
        var days: [(day: String, times: [String])] = []
        for date in planned {
            if days.last?.day == day(date) { days[days.count - 1].times.append(time(date)) } else { days.append((day(date), [time(date)])) }
        }
        let text = days.map { d in
            let times = d.times.formatted(.list(type: .and))
            return d.day == day(due) && (days.count > 1 || d.day == day(now)) ? String(localized: "at \(times)") : String(localized: "on \(d.day) at \(times)")
        }
        return String(localized: "Yells \(text.formatted(.list(type: .and))), then every 10 minutes until you act.")
    }
}
