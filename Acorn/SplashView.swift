import CoreText
import SwiftUI

/// Launch screen that writes the app's name ("Acorn") in script, as if by hand, over the celestial sky,
/// then calls `onFinish` so the app can fade to the main screen.
struct SplashView: View {
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How much of the lettering's outline has been drawn (0...1).
    @State private var writeProgress: CGFloat = 0
    /// The solid "ink" that fills the letters in once they've been traced.
    @State private var inkOpacity = 0.0

    /// Grows the finished title so it rushes toward the viewer before the splash fades.
    @State private var titleScale: CGFloat = 1

    private let title = "Acorn"
    private let writeSeconds = 2.4
    private let inkSeconds = 0.7
    /// How long the finished title stays still before expanding.
    private let holdSeconds = 3.0
    private let expandSeconds = 1.0

    var body: some View {
        ZStack {
            CelestialBackground()
                .ignoresSafeArea()

            ZStack {
                ScriptTextShape(text: title)
                    .fill(.white)
                    .opacity(inkOpacity)
                // The pen: traces each letter's outline from left to right.
                ScriptTextShape(text: title)
                    .trim(from: 0, to: writeProgress)
                    .stroke(.white, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }
            .shadow(color: .white.opacity(0.35), radius: 10)
            .frame(maxWidth: 340, maxHeight: 130)
            .padding(.horizontal, 32)
            .scaleEffect(titleScale)
        }
        .preferredColorScheme(.dark)
        .accessibilityElement()
        .accessibilityLabel(Text(title))
        .task {
            if reduceMotion {
                // Show the finished lettering without the writing or expanding animations.
                writeProgress = 1
                inkOpacity = 1
                try? await Task.sleep(for: .seconds(holdSeconds))
                onFinish()
                return
            }

            // 1. Write the title.
            withAnimation(.easeInOut(duration: writeSeconds)) { writeProgress = 1 }
            // Start filling in the ink just before the pen finishes.
            try? await Task.sleep(for: .seconds(writeSeconds - 0.4))
            withAnimation(.easeIn(duration: inkSeconds)) { inkOpacity = 1 }
            try? await Task.sleep(for: .seconds(inkSeconds))

            // 2. Hold the finished title.
            try? await Task.sleep(for: .seconds(holdSeconds))

            // 3. Expand the title, speeding up as it grows.
            withAnimation(.easeIn(duration: expandSeconds)) { titleScale = 6 }
            // 4. Partway through, start fading to the main screen so the two overlap smoothly.
            try? await Task.sleep(for: .seconds(expandSeconds * 0.5))
            onFinish()
        }
    }
}

/// The outline of `text` set in a script font, scaled to fit (and centered in) the shape's frame.
private struct ScriptTextShape: Shape {
    let text: String
    /// Snell Roundhand ships with iOS; falls back to the system font if it's ever missing.
    var fontName = "SnellRoundhand-Bold"

    func path(in rect: CGRect) -> Path {
        let glyphs = Self.glyphPath(for: text, fontName: fontName)
        let bounds = glyphs.boundingBoxOfPath
        guard bounds.width > 0, bounds.height > 0 else { return Path() }

        let scale = min(rect.width / bounds.width, rect.height / bounds.height)
        // Core Text's y axis points up; flip it and center the text in `rect`.
        let transform = CGAffineTransform(translationX: rect.midX, y: rect.midY)
            .scaledBy(x: scale, y: -scale)
            .translatedBy(x: -bounds.midX, y: -bounds.midY)
        return Path(glyphs).applying(transform)
    }

    /// Builds one path from every glyph's outline, in reading order, so trimming the path
    /// draws the letters one after another.
    private static func glyphPath(for text: String, fontName: String) -> CGPath {
        let font = CTFontCreateWithName(fontName as CFString, 100, nil)
        let string = NSAttributedString(
            string: text,
            attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]
        )
        let line = CTLineCreateWithAttributedString(string)
        let runs = CTLineGetGlyphRuns(line) as? [CTRun] ?? []

        let path = CGMutablePath()
        for run in runs {
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: count), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: count), &positions)
            for (glyph, position) in zip(glyphs, positions) {
                guard let outline = CTFontCreatePathForGlyph(font, glyph, nil) else { continue }
                path.addPath(outline, transform: CGAffineTransform(translationX: position.x, y: position.y))
            }
        }
        return path
    }
}

#Preview {
    SplashView {}
}
