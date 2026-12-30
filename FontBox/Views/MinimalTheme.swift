//
//  MinimalTheme.swift
//  FontBox
//
//  Monochrome gallery minimalism + native iOS 26/27 Liquid Glass controls.
//

import SwiftUI
import CoreText
import UIKit

enum MinimalPalette {
    static let paper = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.047, green: 0.047, blue: 0.055, alpha: 1) // #0C0C0E
            : UIColor(red: 0.973, green: 0.973, blue: 0.973, alpha: 1) // #F8F8F8
    })
    static let ink = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.953, green: 0.953, blue: 0.937, alpha: 1) // #F3F3EF
            : UIColor(red: 0.067, green: 0.067, blue: 0.067, alpha: 1) // #111111
    })
    static let mid = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.62, green: 0.62, blue: 0.64, alpha: 1)
            : UIColor(red: 0.435, green: 0.435, blue: 0.435, alpha: 1) // #6F6F6F
    })
    static let soft = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.40, green: 0.40, blue: 0.42, alpha: 1)
            : UIColor(red: 0.639, green: 0.639, blue: 0.639, alpha: 1) // #A3A3A3
    })
    static let line = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(white: 1, alpha: 0.10)
            : UIColor(red: 0.894, green: 0.894, blue: 0.886, alpha: 1) // #E4E4E2
    })
    static let danger = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.92, green: 0.42, blue: 0.42, alpha: 1)
            : UIColor(red: 0.549, green: 0.227, blue: 0.227, alpha: 1) // #8C3A3A
    })
    static let ringTrack = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(white: 1, alpha: 0.14)
            : UIColor(red: 0.871, green: 0.871, blue: 0.855, alpha: 1) // #DEDEDA
    })
}

enum MinimalMotion {
    static let spring = Animation.spring(response: 0.36, dampingFraction: 0.82)
    static let bounce = Animation.spring(response: 0.30, dampingFraction: 0.68)

    static func tap(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }
}

struct MinimalDivider: View {
    var body: some View {
        Rectangle()
            .fill(MinimalPalette.line)
            .frame(height: 1 / UIScreen.main.scale)
    }
}

struct MinimalSectionHeader: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .medium))
                .tracking(1.4)
                .foregroundStyle(MinimalPalette.soft)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.system(size: 10, weight: .regular))
                    .monospacedDigit()
                    .foregroundStyle(MinimalPalette.soft)
            }
        }
    }
}

struct MinimalProgressRing: View {
    let progress: Double
    let centerText: String
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            Circle()
                .stroke(MinimalPalette.ringTrack, lineWidth: 1.25)
            Circle()
                .trim(from: 0, to: max(0, min(1, progress)))
                .stroke(
                    MinimalPalette.ink,
                    style: StrokeStyle(lineWidth: 1.35, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(MinimalMotion.spring, value: progress)
            Text(centerText)
                .font(.system(size: size * 0.22, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(MinimalPalette.ink)
                .contentTransition(.numericText())
        }
        .frame(width: size, height: size)
    }
}

struct MinimalToggleButton: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            MinimalMotion.tap(.light)
            withAnimation(MinimalMotion.bounce) {
                isOn.toggle()
            }
        } label: {
            HStack(spacing: 11) {
                ZStack(alignment: isOn ? .trailing : .leading) {
                    Rectangle()
                        .fill(MinimalPalette.ink)
                        .frame(width: 26, height: 1)
                    Circle()
                        .fill(isOn ? MinimalPalette.ink : MinimalPalette.paper)
                        .overlay(
                            Circle()
                                .strokeBorder(MinimalPalette.ink, lineWidth: 1.2)
                        )
                        .frame(width: 9, height: 9)
                }
                .frame(width: 26, height: 14)

                Text(title)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(MinimalPalette.ink)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct MinimalSlotDots: View {
    let pack: FontPack

    private let shades: [Double] = [1.0, 0.56, 0.30, 0.85]

    var body: some View {
        let slots = BuiltinFontSlot.allCases
        let covered = pack.coveredSlots.count
        HStack(spacing: 7) {
            ForEach(Array(slots.enumerated()), id: \.element.id) { idx, slot in
                let present = pack.entry(for: slot) != nil
                Circle()
                    .fill(present ? MinimalPalette.ink.opacity(shades[idx % shades.count]) : .clear)
                    .overlay(
                        Circle()
                            .strokeBorder(MinimalPalette.ink.opacity(present ? 0 : 0.25), lineWidth: 1)
                    )
                    .frame(width: 8, height: 8)
            }
            Text("\(covered)/\(slots.count)")
                .font(.system(size: 10))
                .monospacedDigit()
                .foregroundStyle(MinimalPalette.soft)
                .padding(.leading, 2)
        }
    }
}

/// Renders lock-screen clock digits (e.g. "09:41") from ADTNumeric.ttc without
/// overlapping glyphs when a TTC subfont has zero/degenerate horizontal advances.
struct ClockGlyphPreview: View {
    let fontURL: URL?
    let text: String
    let size: CGFloat
    var color: Color = MinimalPalette.ink

    var body: some View {
        Canvas { context, canvasSize in
            guard let url = fontURL,
                  let ctFont = Self.pickUsableFont(at: url, size: size) else {
                let fallback = Text(text)
                    .font(.system(size: size, weight: .light))
                    .foregroundStyle(color)
                context.draw(fallback, at: CGPoint(x: 0, y: canvasSize.height / 2), anchor: .leading)
                return
            }

            let chars = Array(text)
            let utf16 = chars.map { UniChar($0.utf16.first ?? 0x20) }
            var glyphs = [CGGlyph](repeating: 0, count: utf16.count)
            CTFontGetGlyphsForCharacters(ctFont, utf16, &glyphs, utf16.count)
            var advances = [CGSize](repeating: .zero, count: glyphs.count)
            CTFontGetAdvancesForGlyphs(ctFont, .horizontal, glyphs, &advances, glyphs.count)

            let uiColor = UIColor(color)
            var x: CGFloat = 0
            let baselineY = (canvasSize.height + CTFontGetAscent(ctFont) - CTFontGetDescent(ctFont)) * 0.5

            for i in chars.indices {
                let ch = chars[i]
                let adv = advances[i].width
                let isColon = ch == ":"
                let minAdv = isColon ? size * 0.22 : size * 0.42
                let slotWidth = adv >= minAdv ? adv : (isColon ? size * 0.28 : size * 0.56)
                let drawOffset = adv >= minAdv ? 0 : (slotWidth - adv) * 0.5

                let attr = NSAttributedString(
                    string: String(ch),
                    attributes: [
                        .font: ctFont,
                        .foregroundColor: uiColor,
                    ]
                )
                context.draw(
                    Text(AttributedString(attr)),
                    at: CGPoint(x: x + drawOffset, y: baselineY - CTFontGetAscent(ctFont) * 0.5),
                    anchor: .leading
                )
                x += slotWidth
            }
        }
        .frame(height: size * 1.15)
    }

    private static func pickUsableFont(at url: URL, size: CGFloat) -> CTFont? {
        guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
              !descriptors.isEmpty else { return nil }
        // Prefer a descriptor whose digits have real positive advances.
        let sample: [UniChar] = Array("09".utf16)
        for desc in descriptors {
            let f = CTFontCreateWithFontDescriptor(desc, size, nil)
            var g = [CGGlyph](repeating: 0, count: sample.count)
            guard CTFontGetGlyphsForCharacters(f, sample, &g, sample.count), g.allSatisfy({ $0 != 0 }) else { continue }
            var adv = [CGSize](repeating: .zero, count: g.count)
            CTFontGetAdvancesForGlyphs(f, .horizontal, g, &adv, g.count)
            if adv.allSatisfy({ $0.width >= size * 0.35 }) {
                return f
            }
        }
        return CTFontCreateWithFontDescriptor(descriptors[0], size, nil)
    }
}
