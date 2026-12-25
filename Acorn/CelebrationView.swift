import SwiftUI

/// A milestone worth celebrating, with the note to show.
struct Celebration: Equatable {
    let title: String
    let message: String

    static let firstPhoto = Celebration(
        title: String(localized: "First Photo!"),
        message: String(localized: "You submitted your first photo.")
    )

    /// Shown after every 7th photo (7, 14, 21, …).
    static func weeks(_ count: Int) -> Celebration {
        if count == 1 {
            Celebration(
                title: String(localized: "One Week!"),
                message: String(localized: "You've taken a whole week of photos.")
            )
        } else {
            Celebration(
                title: String(localized: "\(count) Weeks!"),
                message: String(localized: "You've taken \(count) weeks of photos. Keep it up!")
            )
        }
    }
}

/// Confetti bursting out from the center of the screen, plus a note congratulating the user
/// on a milestone. Dismisses itself after a few seconds, or when tapped.
struct CelebrationView: View {
    let celebration: Celebration
    /// Called when the celebration should be removed.
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isCardVisible = false

    /// How long the celebration stays on screen before dismissing itself.
    private let displaySeconds = 4.0

    var body: some View {
        ZStack {
            // Skip the flying confetti for people who've asked for reduced motion.
            if !reduceMotion {
                ConfettiView()
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            VStack(spacing: 8) {
                Image(systemName: "party.popper.fill")
                    .font(.largeTitle)
                    .imageScale(.large)
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                Text(celebration.title)
                    .font(.title.bold())
                Text(celebration.message)
                    .font(.body)
                    .multilineTextAlignment(.center)
            }
            .padding(24)
            .background(.regularMaterial, in: .rect(cornerRadius: 24))
            .accessibilityElement(children: .combine)
            .padding(32)
            .scaleEffect(isCardVisible || reduceMotion ? 1 : 0.5)
            .opacity(isCardVisible ? 1 : 0)
        }
        .contentShape(.rect)
        .onTapGesture { onFinish() }
        .task {
            withAnimation(.spring(duration: 0.5, bounce: 0.4)) { isCardVisible = true }
            AccessibilityNotification.Announcement("\(celebration.title) \(celebration.message)").post()
            try? await Task.sleep(for: .seconds(displaySeconds))
            onFinish()
        }
    }
}

/// A one-shot burst of confetti from the center of the view that falls away under gravity.
struct ConfettiView: View {
    /// The pieces are randomized once, when the view appears.
    @State private var pieces = (0..<160).map { _ in ConfettiPiece() }
    @State private var startDate = Date.now

    /// How long the burst lasts; pieces fade out over the last second.
    private let duration = 3.5

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let elapsed = timeline.date.timeIntervalSince(startDate)
                guard elapsed < duration else { return }
                let origin = CGPoint(x: size.width / 2, y: size.height / 2)
                // Scale speeds and gravity to the screen so the burst fills it on any device.
                let unit = size.height
                let gravity = 0.4 * unit
                let fade = min(1, duration - elapsed)
                let t = elapsed

                for piece in pieces {
                    // Air drag slows the outward burst over time: distance = v * (1 - e^(-kt)) / k.
                    let travel = (1 - exp(-piece.drag * t)) / piece.drag
                    let x = origin.x + piece.velocity.dx * unit * travel
                    let y = origin.y + piece.velocity.dy * unit * travel + 0.5 * gravity * t * t

                    var pieceContext = context
                    pieceContext.opacity = fade
                    pieceContext.translateBy(x: x, y: y)
                    pieceContext.rotate(by: .radians(piece.spin * t + piece.initialAngle))
                    // Squash horizontally over time to look like the piece is flipping in 3D.
                    pieceContext.scaleBy(x: cos(piece.flipSpeed * t), y: 1)

                    let rect = CGRect(
                        x: -piece.size.width / 2,
                        y: -piece.size.height / 2,
                        width: piece.size.width,
                        height: piece.size.height
                    )
                    let shape = piece.isCircle ? Path(ellipseIn: rect) : Path(rect)
                    pieceContext.fill(shape, with: .color(piece.color))
                }
            }
        }
        .onAppear { startDate = .now }
    }
}

/// Random properties for one piece of confetti.
private struct ConfettiPiece {
    private static let colors: [Color] = [.red, .orange, .yellow, .green, .blue, .purple, .pink, .mint]

    /// Initial velocity, in screen heights per second.
    let velocity: CGVector
    /// How quickly the piece loses its outward speed.
    let drag: Double
    let spin: Double
    let initialAngle: Double
    let flipSpeed: Double
    let size: CGSize
    let color: Color
    let isCircle: Bool

    init() {
        let angle = Double.random(in: 0..<(2 * .pi))
        let speed = Double.random(in: 0.5...1.6)
        // Bias upward so the burst rises before falling.
        velocity = CGVector(dx: cos(angle) * speed * 0.8, dy: sin(angle) * speed - 0.6)
        drag = .random(in: 1.5...3)
        spin = .random(in: -8...8)
        initialAngle = .random(in: 0..<(2 * .pi))
        flipSpeed = .random(in: 4...12)
        isCircle = Int.random(in: 0..<4) == 0
        size = isCircle
            ? CGSize(width: 8, height: 8)
            : CGSize(width: .random(in: 6...10), height: .random(in: 10...16))
        color = Self.colors.randomElement() ?? .yellow
    }
}

#Preview("First Photo") {
    CelebrationView(celebration: .firstPhoto) {}
}

#Preview("Two Weeks") {
    CelebrationView(celebration: .weeks(2)) {}
}
