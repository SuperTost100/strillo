import AppKit
import SwiftUI

/// Where the mouse is, so the faces can look at it.
@Observable final class Pointer {
    static let shared = Pointer()
    private(set) var location: CGPoint?
    @ObservationIgnored private var lastUpdate = Date.distantPast

    func start() {
        NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { _ in MainActor.assumeIsolated { self.moved() } }
        NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { event in
            MainActor.assumeIsolated { self.moved() }
            return event
        }
    }

    private func moved() {
        guard Date().timeIntervalSince(lastUpdate) > 1 / 30 else { return }
        lastUpdate = Date()
        location = NSEvent.mouseLocation
    }
}

/// The window a view is in, so a face knows where on the screen it is.
final class WindowBox {
    weak var window: NSWindow?
}

extension EnvironmentValues {
    @Entry var windowBox: WindowBox? = nil
}

/// Draws a face in a coordinate space `width` units wide. `look` is the direction to the pointer, up to 1 unit long.
struct FaceCanvas: View {
    @Environment(\.windowBox) private var box
    var width: CGFloat
    var height: CGFloat
    var eyeLine: CGFloat
    var draw: (inout GraphicsContext, CGPoint) -> Void

    var body: some View {
        GeometryReader { geo in
            let look = look(geo.frame(in: .global))
            Canvas { context, size in
                context.scaleBy(x: size.width / width, y: size.width / width)
                draw(&context, look)
            }
        }
        .aspectRatio(width / height, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func look(_ frame: CGRect) -> CGPoint {
        guard let window = box?.window, let mouse = Pointer.shared.location else { return .zero }
        let eyes = CGPoint(x: window.frame.minX + frame.midX, y: window.frame.maxY - frame.minY - frame.width / width * eyeLine)
        let dx = mouse.x - eyes.x, dy = eyes.y - mouse.y
        let far = max(hypot(dx, dy), 1)
        let reach = min(1, far / 90)
        return CGPoint(x: dx / far * reach, y: dy / far * reach)
    }
}

struct FaceView: View {
    enum Mood { case asleep, annoyed, angry, happy }
    var mood: Mood
    var ink = Theme.ink

    var body: some View {
        // The eyebrows reach a little above the face, so everything is drawn 4 units down.
        FaceCanvas(width: 100, height: height + 4, eyeLine: 30) { context, look in
            context.translateBy(x: 0, y: 4)
            switch mood {
            case .asleep: asleep(context)
            case .annoyed: annoyed(context, look)
            case .angry: angry(context, look)
            case .happy: happy(context, look)
            }
        }
    }

    private var height: CGFloat {
        switch mood {
        case .asleep: 52
        case .annoyed: 74
        case .angry: 96
        case .happy: 62
        }
    }

    private func line(_ c: GraphicsContext, _ width: CGFloat = 5, _ build: (inout Path) -> Void) {
        c.stroke(Path(build), with: .color(ink), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    private func eyes(_ c: GraphicsContext, y: CGFloat, white: CGFloat, pupil: CGFloat, _ look: CGPoint) {
        for x: CGFloat in [30, 70] {
            c.fill(Path(ellipseIn: CGRect(x: x - white, y: y - white, width: white * 2, height: white * 2)), with: .color(.white))
            c.fill(Path(ellipseIn: CGRect(x: x - pupil + look.x * 5, y: y - pupil + look.y * 5, width: pupil * 2, height: pupil * 2)), with: .color(ink))
        }
    }

    private func asleep(_ c: GraphicsContext) {
        line(c) { p in
            for x: CGFloat in [18, 58] {
                p.move(to: CGPoint(x: x, y: 26))
                p.addQuadCurve(to: CGPoint(x: x + 24, y: 26), control: CGPoint(x: x + 12, y: 35))
            }
            p.move(to: CGPoint(x: 40, y: 48))
            p.addQuadCurve(to: CGPoint(x: 60, y: 48), control: CGPoint(x: 50, y: 53))
        }
    }

    private func annoyed(_ c: GraphicsContext, _ look: CGPoint) {
        eyes(c, y: 26, white: 16, pupil: 6, look)
        brows(c, 6, outer: 8, inner: 15)
        c.fill(Path(ellipseIn: CGRect(x: 35, y: 50, width: 30, height: 20)), with: .color(Theme.mouth))
    }

    private func brows(_ c: GraphicsContext, _ width: CGFloat, outer: CGFloat, inner: CGFloat) {
        line(c, width) { p in
            p.move(to: CGPoint(x: 12, y: outer)); p.addLine(to: CGPoint(x: 46, y: inner))
            p.move(to: CGPoint(x: 88, y: outer)); p.addLine(to: CGPoint(x: 54, y: inner))
        }
    }

    private func angry(_ c: GraphicsContext, _ look: CGPoint) {
        eyes(c, y: 26, white: 18, pupil: 5, look)
        brows(c, 7, outer: 2, inner: 16)
        c.fill(Path { p in
            p.move(to: CGPoint(x: 16, y: 56))
            p.addQuadCurve(to: CGPoint(x: 84, y: 56), control: CGPoint(x: 50, y: 42))
            p.addQuadCurve(to: CGPoint(x: 50, y: 94), control: CGPoint(x: 86, y: 94))
            p.addQuadCurve(to: CGPoint(x: 16, y: 56), control: CGPoint(x: 14, y: 94))
        }, with: .color(Theme.mouth))
        c.fill(Path { p in
            p.move(to: CGPoint(x: 24, y: 53))
            p.addQuadCurve(to: CGPoint(x: 76, y: 53), control: CGPoint(x: 50, y: 45))
            p.addLine(to: CGPoint(x: 74, y: 62))
            p.addQuadCurve(to: CGPoint(x: 26, y: 62), control: CGPoint(x: 50, y: 56))
        }, with: .color(.white))
        c.fill(Path { p in
            p.move(to: CGPoint(x: 34, y: 88))
            p.addQuadCurve(to: CGPoint(x: 66, y: 88), control: CGPoint(x: 50, y: 72))
            p.addQuadCurve(to: CGPoint(x: 34, y: 88), control: CGPoint(x: 50, y: 97))
        }, with: .color(Color(hex: 0xff8d86)))
    }

    private func happy(_ c: GraphicsContext, _ look: CGPoint) {
        eyes(c, y: 24, white: 15, pupil: 8, look)
        line(c) { p in
            p.move(to: CGPoint(x: 36, y: 52))
            p.addQuadCurve(to: CGPoint(x: 64, y: 52), control: CGPoint(x: 50, y: 64))
        }
    }
}

/// The eyes above the screen-filling mouth. They get angrier with each level.
struct BigEyes: View {
    var level: Int

    var body: some View {
        FaceCanvas(width: 400, height: 130, eyeLine: 82) { c, look in
            let slant = CGFloat(level) * 8, pupil = CGFloat(22 - level * 3)
            for x: CGFloat in [120, 280] {
                c.fill(Path(ellipseIn: CGRect(x: x - 46, y: 36, width: 92, height: 92)), with: .color(.white))
                c.fill(Path(ellipseIn: CGRect(x: x - pupil + look.x * 22, y: 82 - pupil + look.y * 22, width: pupil * 2, height: pupil * 2)), with: .color(Theme.ink))
            }
            c.stroke(Path { p in
                p.move(to: CGPoint(x: 48, y: 38 - slant)); p.addLine(to: CGPoint(x: 176, y: 46 + slant))
                p.move(to: CGPoint(x: 352, y: 38 - slant)); p.addLine(to: CGPoint(x: 224, y: 46 + slant))
            }, with: .color(Theme.ink), style: StrokeStyle(lineWidth: 20, lineCap: .round))
        }
    }
}

extension NSImage {
    /// The small shouting face in the menu bar.
    static let menuBarFace: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            let p = NSBezierPath(roundedRect: NSRect(x: 1, y: 1, width: 16, height: 16), xRadius: 4, yRadius: 4)
            p.appendOval(in: NSRect(x: 4.4, y: 4.6, width: 3.2, height: 3.2))
            p.appendOval(in: NSRect(x: 10.4, y: 4.6, width: 3.2, height: 3.2))
            p.move(to: NSPoint(x: 4.5, y: 10))
            p.line(to: NSPoint(x: 13.5, y: 10))
            p.curve(to: NSPoint(x: 9, y: 15), controlPoint1: NSPoint(x: 13.5, y: 13), controlPoint2: NSPoint(x: 11.5, y: 15))
            p.curve(to: NSPoint(x: 4.5, y: 10), controlPoint1: NSPoint(x: 6.5, y: 15), controlPoint2: NSPoint(x: 4.5, y: 13))
            p.windingRule = .evenOdd
            NSColor.black.setFill()
            p.fill()
            return true
        }
        image.isTemplate = true
        return image
    }()
}
