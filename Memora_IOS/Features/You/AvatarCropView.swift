//
//  AvatarCropView.swift
//  Move-and-scale editor for a new profile picture: the photo sits under a circular mask;
//  drag to move, pinch to zoom (double-tap resets). Returns a 512×512 square image of
//  exactly what is inside the circle.
//

import SwiftUI
import UIKit

/// A picked photo waiting to be cropped (Identifiable for fullScreenCover).
struct PendingAvatar: Identifiable {
    let id = UUID()
    let image: UIImage
}

struct AvatarCropView: View {
    let image: UIImage
    let onCancel: () -> Void
    let onChoose: (UIImage) -> Void

    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    /// Diameter of the crop circle in points (set from the layout).
    @State private var side: CGFloat = 0

    private let maxScale: CGFloat = 5

    /// Points on screen per image point at scale 1: the image just fills the circle.
    private var baseScale: CGFloat {
        guard side > 0, image.size.width > 0, image.size.height > 0 else { return 1 }
        return side / min(image.size.width, image.size.height)
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let circle = max(0, min(geo.size.width, geo.size.height) - 48)
                ZStack {
                    Color.black.ignoresSafeArea()

                    Image(uiImage: image)
                        .resizable()
                        .frame(width: image.size.width * baseScale, height: image.size.height * baseScale)
                        .scaleEffect(scale)
                        .offset(offset)
                        .accessibilityHidden(true)

                    // Dim everything outside the circle.
                    Rectangle()
                        .fill(Color.black.opacity(0.6))
                        .mask {
                            Rectangle()
                                .overlay {
                                    Circle()
                                        .frame(width: side, height: side)
                                        .blendMode(.destinationOut)
                                }
                                .compositingGroup()
                        }
                        .allowsHitTesting(false)

                    Circle()
                        .stroke(Color.white.opacity(0.9), lineWidth: 1.5)
                        .frame(width: side, height: side)
                        .allowsHitTesting(false)

                    VStack {
                        Spacer()
                        Text("Drag to move · Pinch to zoom")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.8))
                            .padding(.bottom, 24)
                    }
                    .allowsHitTesting(false)
                }
                .contentShape(Rectangle())
                .gesture(SimultaneousGesture(dragGesture, zoomGesture))
                .onTapGesture(count: 2) { withAnimation(.snappy) { reset() } }
                .onAppear { side = circle }
                .onChange(of: circle) { _, new in side = new; offset = clamp(offset, scale: scale); lastOffset = offset }
            }
            .navigationTitle("Move and Scale")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(.black, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Choose") { onChoose(cropped()) }
                        .fontWeight(.semibold)
                        .disabled(side <= 0)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Profile picture editor")
        .accessibilityHint("Drag to move the photo, pinch to zoom. Double-tap to reset.")
    }

    // MARK: Gestures

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                let proposed = CGSize(width: lastOffset.width + value.translation.width,
                                      height: lastOffset.height + value.translation.height)
                offset = clamp(proposed, scale: scale)
            }
            .onEnded { _ in lastOffset = offset }
    }

    private var zoomGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                scale = min(max(lastScale * value.magnification, 1), maxScale)
                offset = clamp(offset, scale: scale)
            }
            .onEnded { _ in
                lastScale = scale
                lastOffset = offset
            }
    }

    private func reset() {
        scale = 1; lastScale = 1
        offset = .zero; lastOffset = .zero
    }

    /// Keeps the image covering the whole circle (no empty edges).
    private func clamp(_ proposed: CGSize, scale: CGFloat) -> CGSize {
        let w = image.size.width * baseScale * scale
        let h = image.size.height * baseScale * scale
        let maxX = max(0, (w - side) / 2)
        let maxY = max(0, (h - side) / 2)
        return CGSize(width: min(max(proposed.width, -maxX), maxX),
                      height: min(max(proposed.height, -maxY), maxY))
    }

    // MARK: Crop

    /// Renders exactly what is inside the circle as a square image of ImageProcessing.avatarPixels.
    private func cropped() -> UIImage {
        let pointsPerImagePoint = baseScale * scale
        let cropSide = side / pointsPerImagePoint                 // crop square, in image points
        let centerX = image.size.width / 2 - offset.width / pointsPerImagePoint
        let centerY = image.size.height / 2 - offset.height / pointsPerImagePoint
        let originX = centerX - cropSide / 2
        let originY = centerY - cropSide / 2

        let out = CGFloat(ImageProcessing.avatarPixels)
        let k = out / cropSide
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: out, height: out), format: format).image { _ in
            image.draw(in: CGRect(x: -originX * k, y: -originY * k,
                                  width: image.size.width * k, height: image.size.height * k))
        }
    }
}
