import SwiftUI
import UIKit

enum Covers {
    /// A cover bundled with the app (sample data only).
    static func image(_ name: String) -> UIImage? {
        UIImage(named: name) ?? UIImage(named: "\(name).jpg")
    }
}

/// "The cover, staged": the whole cover sharp in the middle, never cropped,
/// on a blurred backdrop of the same cover.
struct StagedCover: View {
    let image: UIImage?
    /// Shown when the book has no cover.
    var title: String = ""
    /// Share of the height the sharp cover takes.
    var coverHeight: CGFloat = 0.78
    var blurRadius: CGFloat = 30
    /// Vertical centre of the sharp cover, as a share of the height.
    var coverCenterY: CGFloat = 0.5

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .blur(radius: blurRadius, opaque: true)
                        .overlay(Color.black.opacity(0.2))
                        .clipped()
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(height: geo.size.height * coverHeight)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .shadow(color: .black.opacity(0.45), radius: 14, y: 8)
                        .position(x: geo.size.width / 2, y: geo.size.height * coverCenterY)
                } else {
                    // Until "the voice, drawn" (round 3c) is built: a plain field.
                    LinearGradient(colors: [Color(white: 0.22), Color(white: 0.08)],
                                   startPoint: .top, endPoint: .bottom)
                    Image(systemName: "book.closed")
                        .font(.system(size: min(geo.size.height * 0.22, 64), weight: .light))
                        .foregroundStyle(.white.opacity(0.35))
                        .position(x: geo.size.width / 2, y: geo.size.height * coverCenterY)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .accessibilityHidden(true)
    }
}

/// A plain poster: the whole cover at 2:3.
struct Poster: View {
    let image: UIImage?
    let label: String

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Color.gray.opacity(0.3)
            }
        }
        .aspectRatio(2.0 / 3.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement()
        .accessibilityLabel(label)
    }
}

/// Section header in the Apple TV style: bold title with a chevron.
struct ShelfHeader: View {
    let title: String
    var note: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.title3.weight(.bold))
            Image(systemName: "chevron.right")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.secondary)
            Spacer()
            if let note {
                Text(note)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Label that marks made-up content on a screen.
struct SampleTag: View {
    var body: some View {
        Text("Sample data")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.ultraThinMaterial, in: Capsule())
            .environment(\.colorScheme, .dark)
    }
}
