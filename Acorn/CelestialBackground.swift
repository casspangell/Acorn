import CoreMotion
import SwiftUI

/// A dark, starry sky with soft glowing orbs of color that drift slowly and blend into each other.
/// Tipping the phone pushes the orbs toward the low side of the screen. They slowly settle
/// back once the phone is held still, so whatever angle it's held at becomes the new "level".
struct CelestialBackground: View {
    /// Stops the animation and motion updates (for example, while something covers the screen).
    var isPaused = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var simulation = OrbSimulation()
    @State private var tiltSensor = TiltSensor()
    @State private var stars = (0..<110).map { _ in Star() }

    private var isAnimating: Bool { !isPaused && !reduceMotion }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !isAnimating)) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSinceReferenceDate
                simulation.step(to: timeline.date, gravity: tiltSensor.gravity)

                drawSky(in: &context, size: size)
                drawStars(in: &context, size: size, time: time)
                drawOrbs(in: &context, size: size, time: time)
            }
        }
        .accessibilityHidden(true)
        .onAppear { updateSensor() }
        .onDisappear { tiltSensor.stop() }
        .onChange(of: isAnimating) { updateSensor() }
    }

    private func updateSensor() {
        if isAnimating {
            tiltSensor.start()
        } else {
            tiltSensor.stop()
        }
    }

    // MARK: - Drawing

    private func drawSky(in context: inout GraphicsContext, size: CGSize) {
        let rect = CGRect(origin: .zero, size: size)
        context.fill(Path(rect), with: .linearGradient(
            Gradient(colors: [
                Color(red: 0.02, green: 0.02, blue: 0.07),
                Color(red: 0.05, green: 0.03, blue: 0.14),
                Color(red: 0.09, green: 0.03, blue: 0.17),
            ]),
            startPoint: .zero,
            endPoint: CGPoint(x: size.width, y: size.height)
        ))
    }

    private func drawStars(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        // Stars shift a little with the tilt too, for a sense of depth behind the orbs.
        let parallax = simulation.tilt
        for star in stars {
            let twinkle = 0.55 + 0.45 * sin(time * star.twinkleSpeed + star.phase)
            let x = (star.position.x + parallax.dx * 0.02 * star.depth) * size.width
            let y = (star.position.y + parallax.dy * 0.02 * star.depth) * size.height
            let rect = CGRect(x: x - star.size / 2, y: y - star.size / 2, width: star.size, height: star.size)
            context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(star.brightness * twinkle)))
        }
    }

    private func drawOrbs(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        // Adding light where orbs overlap makes them melt into each other and mix colors.
        context.blendMode = .plusLighter
        let scale = max(size.width, size.height)
        for orb in simulation.orbs {
            // Each orb slowly expands and retracts. Two out-of-step waves are mixed so each
            // breath is a little different in size and length rather than a steady pulse.
            let breath = 0.7 * sin(time * orb.breathSpeed + orb.phase)
                + 0.3 * sin(time * orb.breathSpeed * 0.47 + orb.phase * 2)
            let radius = orb.radius * scale * (1 + orb.breathDepth * breath)
            let center = CGPoint(x: orb.position.x * size.width, y: orb.position.y * size.height)
            let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: rect), with: .radialGradient(
                Gradient(stops: [
                    .init(color: orb.color.opacity(0.32), location: 0),
                    .init(color: orb.color.opacity(0.1), location: 0.5),
                    .init(color: orb.color.opacity(0), location: 1),
                ]),
                center: center,
                startRadius: 0,
                endRadius: radius
            ))
        }
        context.blendMode = .normal
    }
}

// MARK: - Motion

/// Reads which way gravity points relative to the phone. Device motion doesn't need a
/// permission prompt. On devices without motion sensors (like the simulator) `gravity` is nil
/// and the orbs just drift on their own.
private final class TiltSensor {
    private let manager = CMMotionManager()

    /// Gravity in the phone's coordinates (x toward the right edge, y toward the top), in g.
    var gravity: CGVector? {
        guard let gravity = manager.deviceMotion?.gravity else { return nil }
        return CGVector(dx: gravity.x, dy: gravity.y)
    }

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 60
        // Polled each frame through `gravity`, so no update handler is needed.
        manager.startDeviceMotionUpdates()
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
    }
}

// MARK: - Simulation

/// Moves the orbs each frame. Positions are in unit coordinates (0...1 across the screen),
/// so the same motion works on any screen size.
private final class OrbSimulation {
    struct Orb {
        var position: CGPoint
        var velocity = CGVector.zero
        let color: Color
        /// Radius as a fraction of the screen's longer side.
        let radius: CGFloat
        /// How strongly tilting moves this orb, so they don't all move in lockstep.
        let weight: Double
        // Slow, looping wander path the orb drifts along when the phone is still.
        let wanderAmplitude: CGVector
        let wanderSpeed: CGVector
        let phase: Double
        /// How fast the orb expands and retracts (radians per second).
        let breathSpeed: Double
        /// How much the orb grows and shrinks, as a fraction of its radius.
        let breathDepth: Double

        /// Where the orb drifts toward at `time`. A main slow sweep plus a smaller, slower
        /// curl on each axis makes a looping, ever-changing path instead of a plain oval.
        func home(at time: TimeInterval) -> CGPoint {
            let x = 0.75 * sin(time * wanderSpeed.dx + phase)
                + 0.25 * sin(time * wanderSpeed.dy * 0.61 + phase * 2.1)
            let y = 0.75 * cos(time * wanderSpeed.dy + phase * 1.3)
                + 0.25 * cos(time * wanderSpeed.dx * 0.53 + phase * 0.7)
            return CGPoint(x: 0.5 + wanderAmplitude.dx * x, y: 0.5 + wanderAmplitude.dy * y)
        }
    }

    private static let colors: [Color] = [
        Color(red: 0.55, green: 0.25, blue: 0.95), // violet
        Color(red: 0.95, green: 0.30, blue: 0.60), // pink
        Color(red: 0.20, green: 0.75, blue: 0.95), // cyan
        Color(red: 0.25, green: 0.35, blue: 0.95), // blue
        Color(red: 1.00, green: 0.60, blue: 0.30), // amber
        Color(red: 0.30, green: 0.90, blue: 0.70), // teal
    ]

    /// How strongly orbs are pulled back toward their wander path.
    private let springStrength = 0.8
    /// How strongly tilting pushes the orbs (screen widths per second² per g of tilt).
    private let tiltStrength = 1.3
    /// How quickly orbs lose speed, so they glide rather than bounce.
    private let damping = 1.6
    /// Seconds for a held angle to become the new "level".
    private let levelingSeconds = 4.0

    private(set) var orbs: [Orb]
    /// The current tilt away from "level", in screen directions (x right, y down).
    private(set) var tilt = CGVector.zero
    private var level: CGVector?
    private var lastDate: Date?

    init() {
        let now = Date.now.timeIntervalSinceReferenceDate
        orbs = Self.colors.map { color in
            let orb = Orb(
                position: .zero,
                color: color,
                radius: .random(in: 0.2...0.3),
                weight: .random(in: 0.6...1.3),
                // Spread out across the screen so they meet now and then rather than piling up.
                wanderAmplitude: CGVector(dx: .random(in: 0.3...0.45), dy: .random(in: 0.3...0.45)),
                // A full sweep across its path takes roughly 25–50 seconds: slow, but visible.
                wanderSpeed: CGVector(dx: .random(in: 0.12...0.25), dy: .random(in: 0.12...0.25)),
                phase: .random(in: 0..<(2 * .pi)),
                // One full grow-and-shrink takes roughly 15–30 seconds.
                breathSpeed: .random(in: 0.2...0.4),
                // At full size an orb is up to about 2½× its smallest size.
                breathDepth: .random(in: 0.35...0.45)
            )
            var placed = orb
            placed.position = orb.home(at: now)
            return placed
        }
    }

    func step(to date: Date, gravity: CGVector?) {
        // Cap the step so a long pause (e.g. returning from the background) doesn't make orbs jump.
        let dt = min(lastDate.map { date.timeIntervalSince($0) } ?? 0, 1.0 / 20)
        lastDate = date
        guard dt > 0 else { return }

        if let gravity {
            // "Level" slowly follows the phone, so tilt only reflects recent changes in angle.
            let follow = 1 - exp(-dt / levelingSeconds)
            let level = level.map {
                CGVector(dx: $0.dx + (gravity.dx - $0.dx) * follow, dy: $0.dy + (gravity.dy - $0.dy) * follow)
            } ?? gravity
            self.level = level
            // The phone's y axis points up, the screen's points down.
            tilt = CGVector(dx: gravity.dx - level.dx, dy: -(gravity.dy - level.dy))
        }

        let time = date.timeIntervalSinceReferenceDate
        let friction = exp(-damping * dt)
        for index in orbs.indices {
            var orb = orbs[index]
            let home = orb.home(at: time)
            let ax = (home.x - orb.position.x) * springStrength + tilt.dx * tiltStrength * orb.weight
            let ay = (home.y - orb.position.y) * springStrength + tilt.dy * tiltStrength * orb.weight
            orb.velocity.dx = (orb.velocity.dx + ax * dt) * friction
            orb.velocity.dy = (orb.velocity.dy + ay * dt) * friction
            // Keep orbs mostly on screen; they can peek just past the edges.
            orb.position.x = min(max(orb.position.x + orb.velocity.dx * dt, -0.15), 1.15)
            orb.position.y = min(max(orb.position.y + orb.velocity.dy * dt, -0.15), 1.15)
            orbs[index] = orb
        }
    }
}

/// A fixed point of light in the sky.
private struct Star {
    let position = CGPoint(x: .random(in: 0...1), y: .random(in: 0...1))
    let size = CGFloat.random(in: 1.2...3)
    let brightness = Double.random(in: 0.45...1)
    let twinkleSpeed = Double.random(in: 0.5...2)
    let phase = Double.random(in: 0..<(2 * .pi))
    /// Farther stars (lower depth) shift less when the phone tilts.
    let depth = Double.random(in: 0.3...1)
}

#Preview {
    CelestialBackground()
        .ignoresSafeArea()
}
