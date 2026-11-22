import AppKit
import ClipnoirCore
import QuartzCore
import SwiftUI

/// A frosted surface whose input is public display metadata. Decoys are fixed for every item.
@MainActor
final class FrostView: NSView {
    enum Style { case inline, pane }
    fileprivate static let maskFontSize: CGFloat = 11
    fileprivate static let maskInset: CGFloat = 8

    private let style: Style
    private let reveal: (() -> Void)?
    private let host: NSHostingView<FrostSurface>
    private var transition: Task<Void, Never>?
    private weak var unveiled: NSView?
    private var selected: Bool
    private var maskLabel: String
    private var requiresAuthentication: Bool

    init(style: Style, maskLabel: String, selected: Bool = false, requiresAuthentication: Bool = false, reveal: (() -> Void)? = nil) {
        self.style = style; self.maskLabel = maskLabel; self.selected = selected; self.reveal = reveal
        self.requiresAuthentication = requiresAuthentication
        host = NSHostingView(rootView: FrostSurface(style: style, maskLabel: maskLabel, selected: selected,
                                                    requiresAuthentication: requiresAuthentication, reveal: reveal))
        super.init(frame: .zero)
        wantsLayer = true
        clipsToBounds = true
        host.sizingOptions = []
        host.frame = bounds
        host.autoresizingMask = [.width, .height]
        addSubview(host)
    }

    required init?(coder: NSCoder) { nil }

    var minimumInlineWidth: CGFloat {
        let font = NSFont.systemFont(ofSize: Self.maskFontSize, weight: .semibold)
        return ceil((maskLabel as NSString).size(withAttributes: [.font: font]).width) + 2 * Self.maskInset
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        style == .inline ? nil : super.hitTest(point)
    }

    func update(maskLabel: String, selected: Bool, requiresAuthentication: Bool = false) {
        guard self.maskLabel != maskLabel || self.selected != selected || self.requiresAuthentication != requiresAuthentication else { return }
        self.maskLabel = maskLabel; self.selected = selected
        self.requiresAuthentication = requiresAuthentication
        host.rootView = FrostSurface(style: style, maskLabel: maskLabel, selected: selected,
                                     requiresAuthentication: requiresAuthentication, reveal: reveal)
    }

    func reset() {
        transition?.cancel()
        transition = nil
        unveiled?.layer?.mask = nil
        unveiled?.layer?.removeAnimation(forKey: "defrost")
        unveiled = nil
        layer?.mask = nil
        layer?.removeAnimation(forKey: "defrost")
        layer?.opacity = 1
        setAccessibilityHidden(false)
        isHidden = false
    }

    /// Clip the two surfaces independently so the veil still covers only synthetic glyphs.
    func defrost(revealing content: NSView) {
        reset()
        setAccessibilityHidden(true)
        content.wantsLayer = true
        guard let frostLayer = layer, let contentLayer = content.layer else { isHidden = true; return }
        unveiled = content
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.duration = 0.18
            fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
            fade.fromValue = 0; fade.toValue = 1
            contentLayer.add(fade, forKey: "defrost")
            fade.fromValue = 1; fade.toValue = 0
            frostLayer.opacity = 0
            frostLayer.add(fade, forKey: "defrost")
        } else {
            let frost = frostLayer.bounds
            let ink = contentLayer.bounds
            Self.wipe(contentLayer, from: CGRect(x: 0, y: 0, width: 0, height: ink.height), to: ink)
            Self.wipe(frostLayer, from: frost, to: CGRect(x: frost.width, y: 0, width: 0, height: frost.height))
        }
        transition = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(180)) }
            catch { return }
            guard !Task.isCancelled, let self else { return }
            reset()
            isHidden = true
            setAccessibilityHidden(true)
        }
    }

    private static func wipe(_ layer: CALayer, from: CGRect, to: CGRect) {
        let mask = CAShapeLayer()
        mask.path = CGPath(rect: to, transform: nil)
        let animation = CABasicAnimation(keyPath: "path")
        animation.fromValue = CGPath(rect: from, transform: nil)
        animation.toValue = mask.path
        animation.duration = 0.18
        animation.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1)
        layer.mask = mask
        mask.add(animation, forKey: "defrost")
    }
}

private struct FrostSurface: View {
    let style: FrostView.Style
    let maskLabel: String
    let selected: Bool
    let requiresAuthentication: Bool
    let reveal: (() -> Void)?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var inline: Bool { style == .inline }
    private var dark: Bool { colorScheme == .dark }
    private var highContrast: Bool { contrast == .increased }
    private var solid: Bool { highContrast || reduceTransparency }
    private var paper: NSColor { dark ? Self.color(0x1c1e22) : .white }
    private var normalInk: Color { Color(nsColor: dark ? Self.color(0xf3f5f8) : Self.color(0x1c1e22)) }
    private var ink: Color { selected && !solid ? Color(nsColor: .alternateSelectedControlTextColor) : normalInk }
    private var muted: Color {
        highContrast || selected ? ink : Color(nsColor: dark ? Self.color(0xd5dce5) : Self.color(0x454e59))
    }
    private var veil: Color {
        if highContrast { return Color(nsColor: paper) }
        if reduceTransparency { return Color(nsColor: Self.color(dark ? 0x5f6b78 : 0xd5dce5)) }
        if selected { return .black.opacity(0.18) }
        let tint = dark ? Self.color(0x30363e) : .white
        if inline { return Color(nsColor: tint).opacity(0.48) }
        // The mock mixes 78% paper into the translucent veil in premultiplied sRGB.
        let alpha = 0.78 + 0.22 * 0.48
        return Color(nsColor: paper.blended(withFraction: 0.22 * 0.48 / alpha, of: tint) ?? paper).opacity(alpha)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: inline ? 4 : 0)
        veil.accessibilityHidden(true)
            .background {
                if !solid { decoys.accessibilityHidden(true) }
            }
            .overlay(alignment: .top) {
                if highContrast {
                    shape.strokeBorder(ink, lineWidth: 1).accessibilityHidden(true)
                } else {
                    Rectangle()
                        .fill(.white.opacity(selected ? 0.22 : (dark ? 0.12 : 0.55)))
                        .frame(height: 1)
                        .accessibilityHidden(true)
                }
            }
            .overlay(alignment: inline ? .leading : .center) {
                if inline {
                    Text(maskLabel)
                        .font(.system(size: FrostView.maskFontSize, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, FrostView.maskInset)
                        .foregroundStyle(ink)
                        .accessibilityHidden(true)
                } else {
                    paneCopy
                }
            }
            .clipShape(shape)
    }

    private var paneCopy: some View {
        VStack(spacing: 8) {
            Text(maskLabel)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(ink)
                .frame(minHeight: thaiLineHeight)
                .accessibilityHidden(true)
            if let reveal {
                Text(requiresAuthentication
                    ? L10n.text("⌘Y to reveal (Touch ID)", comment: "Keyboard and authentication hint for a masked secret")
                    : L10n.text("⌘Y to peek", comment: "Keyboard hint for a masked non-secret in share mode"))
                    .frame(minHeight: thaiLineHeight)
                Text(L10n.text("Reveal one item for 5 seconds.", comment: "Reveal duration note"))
                    .frame(minHeight: thaiLineHeight)
                HStack(spacing: 8) {
                    RevealPushButton(action: reveal)
                        .fixedSize()
                        .overlay {
                            if highContrast {
                                RoundedRectangle(cornerRadius: 6).strokeBorder(ink, lineWidth: 1).allowsHitTesting(false)
                            }
                        }
                    Text(verbatim: "⌘Y").font(.system(size: 11)).accessibilityHidden(true)
                }
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(muted)
        .multilineTextAlignment(.center)
        .padding(24)
    }

    private var thaiLineHeight: CGFloat? { L10n.current.language == .thai ? 24 : nil }

    @ViewBuilder private var decoys: some View {
        if inline {
            Color.clear
                .overlay(alignment: .leading) {
                    Text(verbatim: "xx xxxx xxx xxxxxx xxxx xxxxx xxxx xxxx")
                        .font(.system(size: 15, weight: .semibold))
                        .tracking(1)
                        .foregroundStyle(muted)
                        .fixedSize()
                        .padding(.leading, 8)
                }
                .blur(radius: 2.5)
                .mask(LinearGradient(stops: [.init(color: .black, location: 0),
                                             .init(color: .black, location: 0.76),
                                             .init(color: .clear, location: 1)],
                                     startPoint: .leading, endPoint: .trailing))
        } else {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(0..<8) { line in
                    Text(Self.decoyLines[line % Self.decoyLines.count])
                        .frame(height: 36)
                }
            }
            .font(.system(size: 17, weight: .medium))
            .tracking(1)
            .foregroundStyle(muted)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(16)
            .blur(radius: 14)
            .opacity(0.4)
        }
    }

    private static let decoyLines = [
        "xxxxxxx xxxxxxxx xxxxx",
        "xxxx xxxxxxxx xxxxxx",
        "xxxxxxx xxxx xxxxxxxx",
        "xxxxx xxxxxxxx xxx xxxxx"
    ]

    private static func color(_ hex: Int) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

private struct RevealPushButton: NSViewRepresentable {
    let action: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }
    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(title: L10n.text("frost.revealButton", comment: "Reveal the selected secret"),
                              target: context.coordinator, action: #selector(Coordinator.reveal))
        button.bezelStyle = .push
        button.controlSize = .regular
        button.isEnabled = true
        return button
    }
    func updateNSView(_ button: NSButton, context: Context) {
        context.coordinator.action = action
    }

    @MainActor
    final class Coordinator: NSObject {
        var action: () -> Void
        init(action: @escaping () -> Void) { self.action = action }
        @objc func reveal() { action() }
    }
}

@MainActor
final class RevealHairline: NSView {
    static let duration: TimeInterval = 5

    override func isAccessibilityElement() -> Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(until deadline: ContinuousClock.Instant, color: NSColor) {
        wantsLayer = true
        let remaining = ContinuousClock.now.duration(to: deadline).components
        let seconds = Double(remaining.seconds) + Double(remaining.attoseconds) / 1e18
        guard let layer, seconds > 0 else { return }
        let line = CALayer()
        line.anchorPoint = .zero
        line.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        line.frame = bounds
        effectiveAppearance.performAsCurrentDrawingAppearance { line.backgroundColor = color.cgColor }
        layer.addSublayer(line)
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }

        let drain = CABasicAnimation(keyPath: "transform.scale.x")
        drain.fromValue = min(1, seconds / Self.duration)
        drain.toValue = 0
        drain.duration = seconds
        drain.timingFunction = CAMediaTimingFunction(name: .linear)
        line.transform = CATransform3DMakeScale(0, 1, 1)
        line.add(drain, forKey: "drain")
    }
}

extension IndexEntry {
    var secretMaskLabel: String { L10n.current.mask(for: self) }
}
