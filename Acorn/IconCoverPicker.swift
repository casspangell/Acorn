import SwiftUI

/// Lets the user make a cover image from an icon on a solid background color,
/// as an alternative to choosing a photo.
struct IconCoverPicker: View {
    /// Receives the finished cover image when the user taps Use.
    let onChoose: (UIImage) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var symbol = IconCoverPicker.symbols[0]
    @State private var background = IconCoverPicker.colors[0]

    /// Icons offered, roughly grouped: nature, animals, weather, people and hobbies.
    static let symbols = [
        "leaf.fill", "tree.fill", "camera.macro", "carrot.fill", "mountain.2.fill", "drop.fill",
        "pawprint.fill", "dog.fill", "cat.fill", "bird.fill", "fish.fill", "tortoise.fill",
        "sun.max.fill", "moon.stars.fill", "cloud.sun.fill", "snowflake", "flame.fill", "sparkles",
        "person.fill", "face.smiling", "figure.walk", "figure.run", "figure.yoga", "dumbbell.fill",
        "heart.fill", "star.fill", "house.fill", "camera.fill", "book.fill", "paintbrush.fill",
        "music.note", "fork.knife", "cup.and.saucer.fill", "birthday.cake.fill", "bicycle", "airplane",
    ]

    /// Background colors offered.
    static let colors: [Color] = [
        .green, .mint, .teal, .cyan, .blue, .indigo,
        .purple, .pink, .red, .orange, .yellow, .brown,
        .gray, .black,
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    IconCoverArt(symbol: symbol, background: background)
                        .frame(width: 160, height: 160)
                        .clipShape(.rect(cornerRadius: 24))
                        .accessibilityHidden(true)

                    colorSection
                    iconSection
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Icon Cover")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Use", action: choose)
                }
            }
        }
    }

    private var colorSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Background")
                .font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 40), spacing: 12)], spacing: 12) {
                ForEach(Self.colors, id: \.self) { color in
                    Button {
                        background = color
                    } label: {
                        Circle()
                            .fill(color.gradient)
                            .frame(width: 40, height: 40)
                            .overlay {
                                if color == background {
                                    Circle()
                                        .strokeBorder(.primary, lineWidth: 3)
                                        .padding(-5)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(color.description.capitalized))
                    .accessibilityAddTraits(color == background ? .isSelected : [])
                }
            }
        }
    }

    private var iconSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Icon")
                .font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 52), spacing: 12)], spacing: 12) {
                ForEach(Self.symbols, id: \.self) { name in
                    Button {
                        symbol = name
                    } label: {
                        Image(systemName: name)
                            .font(.title2)
                            .frame(width: 52, height: 52)
                            .foregroundStyle(name == symbol ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                            .background(
                                name == symbol ? AnyShapeStyle(background.gradient) : AnyShapeStyle(.background),
                                in: .rect(cornerRadius: 12)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(name.replacingOccurrences(of: ".fill", with: "").replacingOccurrences(of: ".", with: " ")))
                    .accessibilityAddTraits(name == symbol ? .isSelected : [])
                }
            }
        }
    }

    /// Renders the chosen icon and color into an image and hands it back.
    private func choose() {
        let renderer = ImageRenderer(content:
            IconCoverArt(symbol: symbol, background: background)
                .frame(width: Self.renderSize, height: Self.renderSize)
        )
        renderer.scale = 1
        if let image = renderer.uiImage {
            onChoose(image)
        }
        dismiss()
    }

    /// The rendered cover is square; wide and tall overview cards crop it, so the
    /// icon is kept small enough to stay visible in either.
    private static let renderSize: CGFloat = 1200
}

/// A white icon centered on a gradient of the background color.
struct IconCoverArt: View {
    let symbol: String
    let background: Color

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            Rectangle()
                .fill(background.gradient)
                .overlay {
                    Image(systemName: symbol)
                        .resizable()
                        .scaledToFit()
                        .frame(width: side * 0.4, height: side * 0.4)
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.2), radius: side * 0.02, y: side * 0.01)
                }
        }
    }
}

#Preview {
    IconCoverPicker { _ in }
}
