// language: Swift, file: Theme.swift
// *one place for colour, haptics, chips and the copy toast*
import SwiftUI
import UIKit

enum Palette {
    static let wechat   = Color(red: 0.02, green: 0.72, blue: 0.30)
    static let deep     = Color(red: 0.03, green: 0.36, blue: 0.20)
    static let amber    = Color(red: 0.96, green: 0.62, blue: 0.04)
    static let violet   = Color(red: 0.45, green: 0.35, blue: 0.92)
    static let slate    = Color(red: 0.36, green: 0.42, blue: 0.50)

    static let card     = Color(uiColor: .secondarySystemGroupedBackground)
    static let canvas   = Color(uiColor: .systemGroupedBackground)
    static let hairline = Color(uiColor: .separator)
    static let muted    = Color(uiColor: .secondaryLabel)

    static func forScheme(_ scheme: String) -> Color {
        switch scheme.lowercased() {
        case "weixin": return wechat
        case "wechat": return deep
        case _ where scheme.lowercased().hasPrefix("wx"): return violet
        case "https", "http": return slate
        default: return amber
        }
    }
}

enum Haptic {
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    static func warn() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}

// MARK: - copy

enum Clip {
    static func copy(_ text: String, toast: Binding<String?>?, label: String = "Copied") {
        UIPasteboard.general.string = text
        Haptic.success()
        if let toast {
            withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                toast.wrappedValue = "\(label) · \(text.count > 48 ? String(text.prefix(48)) + "…" : text)"
            }
        }
    }
}

// MARK: - toast

struct ToastBanner: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Palette.wechat)
            Text(text)
                .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Palette.hairline.opacity(0.6), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.14), radius: 12, y: 5)
        .padding(.horizontal, 20)
    }
}

struct ToastModifier: ViewModifier {
    @Binding var message: String?

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if let message {
                ToastBanner(text: message)
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .onAppear {
                        let current = message
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                            if self.message == current {
                                withAnimation(.easeOut(duration: 0.22)) { self.message = nil }
                            }
                        }
                    }
            }
        }
        .animation(.spring(response: 0.30, dampingFraction: 0.85), value: message)
    }
}

extension View {
    func toast(_ message: Binding<String?>) -> some View {
        modifier(ToastModifier(message: message))
    }
}

// MARK: - small components

struct SchemeBadge: View {
    let scheme: String

    var body: some View {
        let tint = Palette.forScheme(scheme)
        Text(scheme.isEmpty ? "?" : scheme)
            .font(.system(size: 10.5, weight: .heavy, design: .rounded))
            .textCase(.uppercase)
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(tint.opacity(0.25), lineWidth: 0.5)
            )
    }
}

struct ParamPill: View {
    let key: String
    let value: String

    var body: some View {
        HStack(spacing: 3) {
            Text(key)
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(Palette.muted)
            Text("=")
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(Palette.hairline)
            Text(value.isEmpty ? "\"\"" : value)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3.5)
        .background(Color(uiColor: .tertiarySystemFill), in: Capsule())
    }
}

/// round one-tap copy affordance used on rows and param lines
struct CopyButton: View {
    var size: CGFloat = 30
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "doc.on.doc")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(Palette.wechat)
                .frame(width: size, height: size)
                .background(Palette.wechat.opacity(0.12), in: Circle())
                .overlay(Circle().strokeBorder(Palette.wechat.opacity(0.22), lineWidth: 0.5))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Copy")
    }
}

struct SectionCard<Content: View>: View {
    let title: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                Text(title.uppercased())
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(Palette.muted)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 7)
            }
            VStack(spacing: 0) { content }
                .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Palette.hairline.opacity(0.5), lineWidth: 0.5)
                )
        }
    }
}

struct MonoText: View {
    let text: String
    var size: CGFloat = 12

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .regular, design: .monospaced))
            .textSelection(.enabled)
    }
}
