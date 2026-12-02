import SwiftUI

// MARK: - X Talk logo
//
// Programmatic art — no bitmap, no copied Android drawable.
// Mirrors `XTalkLogo` in Android `core/designsystem/Brand.kt`:
// rounded speech bubble, linear gradient #2B2468 → #15122F, corner radius
// 28% of width, tail colour #1F1A4C; inside, an "X" of four round-capped
// strokes — top-left teal #22D3B6, top-right amber #FFC145, bottom-right
// coral #FF5C7A, bottom-left violet #7B5CFF — plus a white centre dot and a
// faint white sound arc (alpha 0.35).

struct XTalkLogoView: View {
    var size: CGFloat = 120

    var body: some View {
        Canvas { context, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let corner = w * 0.28

            // Speech-bubble body.
            var bubble = Path()
            bubble.addRoundedRect(
                in: CGRect(x: 0, y: 0, width: w, height: h * 0.88),
                cornerSize: CGSize(width: corner, height: corner)
            )
            context.fill(
                bubble,
                with: .linearGradient(
                    Gradient(colors: [Color(hex: "#2B2468"), Color(hex: "#15122F")]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: w, y: h * 0.88)
                )
            )

            // Tail (bottom-left, pointing down-left like a speech bubble).
            var tail = Path()
            let tailTopY = h * 0.88 - corner * 0.35
            tail.move(to: CGPoint(x: w * 0.22, y: tailTopY))
            tail.addLine(to: CGPoint(x: w * 0.38, y: tailTopY))
            tail.addLine(to: CGPoint(x: w * 0.16, y: h))
            tail.closeSubpath()
            context.fill(tail, with: .color(Color(hex: "#1F1A4C")))

            // The X: four round-capped strokes from the centre outward.
            let cx = w * 0.5
            let cy = h * 0.44
            let arm = w * 0.20
            let lineWidth = w * 0.085
            let arms: [(CGPoint, Color)] = [
                (CGPoint(x: cx - arm, y: cy - arm), Color(hex: "#22D3B6")), // top-left teal
                (CGPoint(x: cx + arm, y: cy - arm), Color(hex: "#FFC145")), // top-right amber
                (CGPoint(x: cx + arm, y: cy + arm), Color(hex: "#FF5C7A")), // bottom-right coral
                (CGPoint(x: cx - arm, y: cy + arm), Color(hex: "#7B5CFF")), // bottom-left violet
            ]
            for (end, color) in arms {
                var stroke = Path()
                stroke.move(to: CGPoint(x: cx, y: cy))
                stroke.addLine(to: end)
                context.stroke(
                    stroke,
                    with: .color(color),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
            }

            // White centre dot.
            let dotRadius = w * 0.045
            context.fill(
                Path(ellipseIn: CGRect(
                    x: cx - dotRadius, y: cy - dotRadius,
                    width: dotRadius * 2, height: dotRadius * 2
                )),
                with: .color(.white)
            )

            // Faint white sound arc (alpha 0.35) to the right of the X.
            var arc = Path()
            arc.addArc(
                center: CGPoint(x: cx, y: cy),
                radius: w * 0.30,
                startAngle: .degrees(-45),
                endAngle: .degrees(45),
                clockwise: false
            )
            context.stroke(
                arc,
                with: .color(.white.opacity(0.35)),
                style: StrokeStyle(lineWidth: w * 0.03, lineCap: .round)
            )
        }
        .frame(width: size, height: size)
        .accessibilityLabel("X Talk")
    }
}

// MARK: - Wordmark
//
// "X Talk", white, ExtraBold, 34pt, letterSpacing 1 — `XTalkWordmark`.

struct XTalkWordmark: View {
    var fontSize: CGFloat = XFontSize.wordmark
    var color: Color = .white

    var body: some View {
        Text("X Talk")
            .font(.system(size: fontSize, weight: .heavy))
            .tracking(1)
            .foregroundColor(color)
    }
}

/// Logo + wordmark together, as used on the splash and onboarding screens.
struct XTalkBrandHeader: View {
    var logoSize: CGFloat = 120
    var showWordmark: Bool = true

    var body: some View {
        VStack(spacing: 16) {
            XTalkLogoView(size: logoSize)
            if showWordmark {
                XTalkWordmark()
            }
        }
    }
}
