import SwiftUI
import UIKit

enum Covers {
    static func image(_ name: String) -> UIImage? {
        UIImage(named: name) ?? UIImage(named: "\(name).jpg")
    }
}

/// "The cover, staged": the whole cover sharp in the middle, never cropped,
/// on a blurred backdrop of the same cover.
struct StagedCover: View {
    let cover: String
    /// Share of the height the sharp cover takes.
    var coverHeight: CGFloat = 0.78
    var blurRadius: CGFloat = 30
    /// Vertical centre of the sharp cover, as a share of the height.
    var coverCenterY: CGFloat = 0.5

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                if let image = Covers.image(cover) {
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
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

/// A plain poster: the whole cover at 2:3.
struct Poster: View {
    let book: BookRef

    var body: some View {
        Group {
            if let image = Covers.image(book.cover) {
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
        .accessibilityLabel("\(book.title), \(book.author)")
    }
}

/// Section header in the Apple TV style: bold title with a chevron.
struct ShelfHeader: View {
    let title: String

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.title3.weight(.bold))
            Image(systemName: "chevron.right")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.secondary)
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
