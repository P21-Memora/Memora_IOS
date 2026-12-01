//
//  Theme.swift
//  Memora — "Afterglow" look (plum dusk palette).
//
//  Client-only styling. Not part of the backend contract.
//  Source: Claude outputs/Memora-Afterglow.zip (README there); design boards on the "Memora — Keepsake style" canvas.
//  Every colour lives in Assets.xcassets with a light and a dark value, so nothing here is hard-coded.
//  Fonts: apply `.fontDesign(.rounded)` once at the root (see README); weight does the rest.
//

import SwiftUI
import UIKit

// MARK: - Tokens

nonisolated enum Theme {
    // Colours (asset catalog names)
    static let accent = Color("AccentColor")     // buttons, selected tab, links
    static let onAccent = Color("OnAccent")      // text and icons on an accent fill
    static let mist = Color("Mist")              // screen background
    static let card = Color("Card")              // solid cards
    static let ink = Color("Ink")                // primary text
    static let inkSoft = Color("InkSoft")        // secondary text, metadata
    static let plumInk = Color("PlumInk")        // accent-coloured text: tags, chip labels, text buttons
    static let plumTint = Color("PlumTint")      // chip and selected-tab backgrounds
    static let rose = Color("Rose")              // bridge between plum and glow
    static let glow = Color("Glow")              // kept glow, favourites, streak
    static let glowInk = Color("GlowInk")        // text in the glow colour
    static let glowTint = Color("GlowTint")      // background of the Kept chip
    static let skyTop = Color("SkyTop")
    static let skyMid = Color("SkyMid")
    static let orbLilac = Color("OrbLilac")
    static let orbMauve = Color("OrbMauve")
    static let orbApricot = Color("OrbApricot")

    // Shape
    static let cardRadius: CGFloat = 24
    static let heroRadius: CGFloat = 30
    static let photoRadius: CGFloat = 20
    static let screenMargin: CGFloat = 20
}

// MARK: - Navigation bar titles

extension Theme {
    /// Navigation titles in heavy SF Rounded and Ink (UIKit bars ignore SwiftUI's `.fontDesign`).
    /// Call once at launch (MyApp.init).
    @MainActor static func configureNavigationBar() {
        func rounded(_ style: UIFont.TextStyle, _ weight: UIFont.Weight) -> UIFont {
            let base = UIFont.preferredFont(forTextStyle: style)
            let font = UIFont.systemFont(ofSize: base.pointSize, weight: weight)
            guard let descriptor = font.fontDescriptor.withDesign(.rounded) else { return font }
            return UIFont(descriptor: descriptor, size: base.pointSize)
        }
        let ink = UIColor(named: "Ink") ?? .label
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: rounded(.largeTitle, .heavy), .foregroundColor: ink]
        bar.titleTextAttributes = [.font: rounded(.headline, .bold), .foregroundColor: ink]
    }
}

// MARK: - Emotion orbs

nonisolated extension Emotion {
    /// Decorative tone for the small orb beside an emotion's word. Always show it WITH the word.
    /// Tones are spread across the family on purpose, so no tone stands for "good" or "bad" feelings.
    var orbColor: Color {
        switch self {
        case .joyful, .relieved, .uncertain: Theme.orbApricot
        case .proud, .anxious: Theme.glow
        case .hopeful, .stressed: Theme.rose
        case .calm, .sad: Theme.orbMauve
        case .grateful, .frustrated: Theme.orbLilac
        }
    }
}

// MARK: - Backgrounds and surfaces

/// The dusk sky behind top-level screens: peach → rose → mist.
struct SkyBackground: View {
    var body: some View {
        LinearGradient(
            stops: [
                .init(color: Theme.skyTop, location: 0),
                .init(color: Theme.skyMid, location: 0.28),
                .init(color: Theme.mist, location: 0.62),
            ],
            startPoint: .top, endPoint: .bottom
        )
        .ignoresSafeArea()
    }
}

/// Frosted surface for floating controls (composer, buttons over photos, the greeting card).
/// iOS 26+: the system glass. Earlier: a thin material with a light rim.
/// Keep content cards (memory cards, summaries) on `memoraCard()`; glass is for things that float.
struct GlassSurface: ViewModifier {
    var radius: CGFloat = Theme.cardRadius

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: .rect(cornerRadius: radius))
        } else {
            content
                .background(.ultraThinMaterial, in: .rect(cornerRadius: radius))
                .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(.white.opacity(0.6), lineWidth: 1))
        }
    }
}

extension View {
    /// Solid white (dark: plum-black) card with a soft plum shadow.
    func memoraCard(radius: CGFloat = Theme.cardRadius) -> some View {
        background(Theme.card, in: .rect(cornerRadius: radius))
            .shadow(color: Theme.accent.opacity(0.08), radius: 20, y: 6)
    }

    func glassSurface(radius: CGFloat = Theme.cardRadius) -> some View {
        modifier(GlassSurface(radius: radius))
    }

    /// A draft that isn't kept yet: see-through with a dashed edge.
    func draftCard(radius: CGFloat = 28) -> some View {
        background(Theme.card.opacity(0.42), in: .rect(cornerRadius: radius))
            .overlay(
                RoundedRectangle(cornerRadius: radius)
                    .strokeBorder(Theme.orbLilac, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
            )
    }
}

// MARK: - Buttons

/// Full-width plum pill: Keep memory, Start writing.
struct PrimaryPillButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.heavy))
            .foregroundStyle(Theme.onAccent)
            .frame(maxWidth: .infinity, minHeight: 54)
            .padding(.horizontal, 20)
            .background(Theme.accent, in: Capsule())
            .shadow(color: Theme.accent.opacity(0.35), radius: 13, y: 10)
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.45)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// Secondary pill: Open conversation, Another prompt.
struct SoftPillButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.heavy))
            .foregroundStyle(Theme.plumInk)
            .frame(minHeight: 48)
            .padding(.horizontal, 20)
            .background(Theme.plumTint, in: Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
    }
}

extension ButtonStyle where Self == PrimaryPillButtonStyle {
    static var memoraPrimary: PrimaryPillButtonStyle { .init() }
}

extension ButtonStyle where Self == SoftPillButtonStyle {
    static var memoraSoft: SoftPillButtonStyle { .init() }
}

// MARK: - Small components

/// Emotion word with its orb. Replaces the accent-tinted capsule in MemoryCard.
struct EmotionChip: View {
    let emotion: Emotion

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(emotion.orbColor)
                .frame(width: 11, height: 11)
                .accessibilityHidden(true)
            Text(emotion.displayName)
        }
        .font(.footnote.weight(.bold))
        .foregroundStyle(Theme.plumInk)
        .padding(.leading, 6)
        .padding(.trailing, 10)
        .padding(.vertical, 4)
        .background(Theme.plumTint, in: Capsule())
    }
}

/// "Kept 9:42 PM" — the warm glow that marks a saved memory.
struct KeptBadge: View {
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(Theme.glow)
                .frame(width: 8, height: 8)
                .shadow(color: Theme.glow, radius: 3)
                .accessibilityHidden(true)
            Text(text)
        }
        .font(.caption.weight(.heavy))
        .foregroundStyle(Theme.glowInk)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Theme.glowTint, in: Capsule())
    }
}

/// Memora's avatar in the conversation: a small sunset orb.
struct MemoraOrb: View {
    var size: CGFloat = 26
    var isThinking = false

    var body: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [Theme.glowTint, Theme.glow, Theme.rose],
                    center: UnitPoint(x: 0.4, y: 0.35),
                    startRadius: 0,
                    endRadius: size * 0.65
                )
            )
            .frame(width: size, height: size)
            .background {
                if isThinking {
                    Circle().fill(Theme.glow.opacity(0.18)).padding(-6)
                }
            }
            .accessibilityHidden(true)
    }
}

// MARK: - Preview

#Preview("Afterglow components") {
    ScrollView {
        VStack(alignment: .leading, spacing: 16) {
            Text("Memories").font(.largeTitle.weight(.heavy))

            VStack(alignment: .leading, spacing: 8) {
                KeptBadge(text: "Kept 9:42 PM")
                Text("One more switchback").font(.title2.weight(.heavy))
                HStack { EmotionChip(emotion: .proud); EmotionChip(emotion: .grateful) }
                Text("#hiking #friends").font(.subheadline.weight(.bold)).foregroundStyle(Theme.plumInk)
            }
            .padding(16)
            .memoraCard()

            VStack(alignment: .leading, spacing: 6) {
                Text("Still forming").font(.caption.weight(.heavy)).foregroundStyle(Theme.accent)
                Text("One more switchback").font(.headline.weight(.heavy))
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .draftCard()

            HStack(spacing: 8) {
                MemoraOrb(isThinking: true)
                Text("Memora is thinking…").font(.footnote.weight(.semibold)).foregroundStyle(Theme.inkSoft)
            }

            Button("Keep memory") {}.buttonStyle(.memoraPrimary)
            Button("Open conversation") {}.buttonStyle(.memoraSoft)
        }
        .padding(Theme.screenMargin)
    }
    .foregroundStyle(Theme.ink)
    .background(SkyBackground())
    .fontDesign(.rounded)
    .tint(Theme.accent)
}
