import SwiftUI
import StrilloCore

/// The face that fills the screen. Its buttons stay still so they're easy to click, and only the eyes, teeth and tongue move.
struct YellView: View {
    var model: AppModel
    var yell: AppModel.Yell
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOpen = false
    @State private var trembles = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            VStack(spacing: 0) {
                BigEyes(level: yell.level)
                    .frame(width: min(w * 0.64, h * 0.92))
                    .padding(.top, h * 0.03)
                    .offset(x: shake * (trembles ? 4 : -4), y: shake * (trembles ? -2 : 2))
                mouth(w, h)
                    .frame(width: min(w * 0.88, 1280))
                    .padding(EdgeInsets(top: h * 0.01, leading: 0, bottom: h * 0.03, trailing: 0))
                    .scaleEffect(y: isOpen || reduceMotion ? 1 : 0.06)
            }
            .frame(width: w, height: h)
            .background(background)
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(yell.note.title)
        .onAppear { withAnimation(Theme.ease) { isOpen = true } }
        .task(id: yell.level) {
            trembles = false
            guard yell.level > 1, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.16).repeatForever()) { trembles = true }
        }
    }

    private var shake: CGFloat { yell.level > 2 && !reduceMotion ? 1 : 0 }
    private var background: Color { [Theme.red, Color(hex: 0xf53a2c), Color(hex: 0xe62619)][min(max(yell.level, 1), 3) - 1] }

    private func mouth(_ w: CGFloat, _ h: CGFloat) -> some View {
        ZStack {
            GeometryReader { geo in
                let mw = geo.size.width, mh = geo.size.height
                Ellipse().fill(Color(hex: 0xb93a42))
                    .frame(width: mw * 0.64, height: mh * 0.6)
                    .position(x: mw / 2, y: mh * 1.02 + (trembles ? 14 : 0))
                teeth.frame(width: mw * 0.76, height: h * 0.085)
                    .position(x: mw / 2, y: h * 0.0425 - (trembles ? 10 : 0))
            }
            words(w, h)
                .padding(EdgeInsets(top: h * 0.09, leading: w * 0.08, bottom: h * 0.04, trailing: w * 0.08))
        }
        .background(Theme.mouth)
        .clipShape(MouthShape())
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
    }

    private var teeth: some View {
        HStack(spacing: 6) { ForEach(0..<7, id: \.self) { _ in Color.white } }
            .clipShape(.rect(bottomLeadingRadius: 26, bottomTrailingRadius: 26))
    }

    private func words(_ w: CGFloat, _ h: CGFloat) -> some View {
        let long = yell.note.title.count > 26
        let size = yell.isPickingTime ? min(max(min(w * 0.07, h * 0.1), 34), 104)
            : long ? min(max(min(w * 0.064, h * 0.09), 30), 92) : min(max(min(w * 0.105, h * 0.15), 40), 150)
        return VStack(spacing: min(max(h * 0.022, 8), 24)) {
            Text(yell.isTest ? String(localized: "No note is due") : When.yell(yell.note, model.now)).font(.system(size: 18, weight: .semibold))
            Text(yell.note.title)
                .font(Theme.brand(size, 800))
                .environment(\._lineHeightMultiple, 0.82)
                .multilineTextAlignment(.center)
                .lineLimit(4)
                .minimumScaleFactor(0.3)
                .frame(maxWidth: size * (long ? 11 : 8))
            if yell.isPickingTime {
                TimePicker(now: model.now, isInMouth: true) { date in if let date { model.later(date) } }.frame(width: 520)
                Button("Back") { model.yell?.isPickingTime = false }.buttonStyle(.pill())
            } else {
                HStack(spacing: 10) {
                    Button("Do it now") { yell.isTest ? model.endYell() : model.startDoing(yell.note) }
                        .buttonStyle(.pill(.white, height: 62, size: 22))
                        .keyboardShortcut(.return, modifiers: .command)
                    Button("Later") { model.pickTime() }.buttonStyle(.pill(.outline))
                    Button("Already done") { yell.isTest ? model.endYell() : model.finish(yell.note) }.buttonStyle(.pill())
                }
            }
            Text("Emergency exit: ⌃ ⌥ ⌘ Esc").font(.system(size: 12, weight: .medium))
        }
    }
}

/// A wide open mouth: almost flat on top, round at the bottom.
nonisolated struct MouthShape: Shape {
    func path(in r: CGRect) -> Path {
        let k: CGFloat = 0.5523  // a cubic curve this far along draws a quarter of an ellipse
        func corner(_ p: inout Path, to end: CGPoint, from start: CGPoint, cornerPoint c: CGPoint) {
            p.addCurve(
                to: end,
                control1: CGPoint(x: start.x + (c.x - start.x) * k, y: start.y + (c.y - start.y) * k),
                control2: CGPoint(x: end.x + (c.x - end.x) * k, y: end.y + (c.y - end.y) * k))
        }
        let top = CGSize(width: r.width * 0.46, height: r.height * 0.24), bottom = CGSize(width: r.width * 0.48, height: r.height * 0.62)
        let points = [
            CGPoint(x: r.maxX - top.width, y: r.minY), CGPoint(x: r.maxX, y: r.minY + top.height),
            CGPoint(x: r.maxX, y: r.maxY - bottom.height), CGPoint(x: r.maxX - bottom.width, y: r.maxY),
            CGPoint(x: r.minX + bottom.width, y: r.maxY), CGPoint(x: r.minX, y: r.maxY - bottom.height),
            CGPoint(x: r.minX, y: r.minY + top.height), CGPoint(x: r.minX + top.width, y: r.minY),
        ]
        return Path { p in
            p.move(to: points[0])
            corner(&p, to: points[1], from: points[0], cornerPoint: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: points[2])
            corner(&p, to: points[3], from: points[2], cornerPoint: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: points[4])
            corner(&p, to: points[5], from: points[4], cornerPoint: CGPoint(x: r.minX, y: r.maxY))
            p.addLine(to: points[6])
            corner(&p, to: points[7], from: points[6], cornerPoint: CGPoint(x: r.minX, y: r.minY))
            p.closeSubpath()
        }
    }
}
