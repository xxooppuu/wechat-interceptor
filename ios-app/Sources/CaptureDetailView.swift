// language: Swift, file: CaptureDetailView.swift
// *tap any param line to copy just that value; the bar copies the whole thing*
import SwiftUI

struct CaptureDetailView: View {
    let record: CaptureRecord
    @ObservedObject var model: StoreModel

    @State private var toast: String?
    @State private var showEditor = false

    private var live: CaptureRecord {
        model.items.first { $0.id == record.id } ?? record
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                paramsCard
                rawCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 90)
        }
        .background(Palette.canvas)
        .navigationTitle(live.scheme.isEmpty ? "Capture" : live.scheme)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack(spacing: 14) {
                    Button {
                        model.togglePin(live)
                    } label: {
                        Image(systemName: live.pinned ? "pin.fill" : "pin")
                            .foregroundStyle(live.pinned ? Palette.amber : Palette.muted)
                    }
                    Button { showEditor = true } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) { actionBar }
        .sheet(isPresented: $showEditor) {
            ParamEditorView(record: live) { edited in
                model.replay(live, params: edited, toast: $toast)
            } onCopy: { text in
                Clip.copy(text, toast: $toast, label: "Copied")
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .toast($toast)
        .tint(Palette.wechat)
    }

    // MARK: - header

    private var header: some View {
        SectionCard(title: "Target") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    SchemeBadge(scheme: live.scheme)
                    Text("\(live.host)\(live.path)")
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .lineLimit(2)
                    Spacer(minLength: 0)
                }

                VStack(spacing: 0) {
                    metaRow("caller", live.sourceApp ?? "unknown", mono: true)
                    metaRow("time", live.ts, mono: true)
                    metaRow("via", live.via, mono: true)
                    metaRow("annotation", live.annotation ?? "-", mono: true)
                    if !live.options.isEmpty {
                        metaRow("options",
                                live.options.sorted { $0.key < $1.key }
                                    .map { "\($0.key)=\($0.value)" }
                                    .joined(separator: "  "),
                                mono: true)
                    }
                }
                .padding(.top, 2)
            }
            .padding(13)
        }
    }

    private func metaRow(_ key: String, _ value: String, mono: Bool) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(key)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .textCase(.uppercase)
                .tracking(0.4)
                .foregroundStyle(Palette.muted)
                .frame(width: 72, alignment: .leading)
            Text(value)
                .font(.system(size: mono ? 11 : 12,
                              weight: .regular,
                              design: mono ? .monospaced : .default))
                .foregroundStyle(.primary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 4)
    }

    // MARK: - params

    private var paramsCard: some View {
        SectionCard(title: "Parameters · \(live.query.count)") {
            if live.orderedParams.isEmpty {
                Text("no query parameters on this URL")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(13)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(live.orderedParams.enumerated()), id: \.offset) { idx, pair in
                        if idx > 0 {
                            Rectangle()
                                .fill(Palette.hairline.opacity(0.35))
                                .frame(height: 0.5)
                                .padding(.leading, 13)
                        }
                        paramRow(pair.0, pair.1)
                    }
                }
            }
        }
    }

    private func paramRow(_ key: String, _ value: String) -> some View {
        Button {
            Clip.copy(value, toast: $toast, label: "\(key) copied")
        } label: {
            HStack(spacing: 10) {
                Text(key)
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.deep)
                    .lineLimit(1)
                    .frame(width: 96, alignment: .leading)

                Text(value.isEmpty ? "\"\"" : value)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "doc.on.doc")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.wechat.opacity(0.85))
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - raw

    private var rawCard: some View {
        SectionCard(title: "Raw URL") {
            HStack(alignment: .top, spacing: 10) {
                MonoText(text: live.raw, size: 11.5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                CopyButton(action: { model.copy(live, toast: $toast) })
            }
            .padding(13)
        }
    }

    // MARK: - action bar

    private var actionBar: some View {
        HStack(spacing: 9) {
            barButton("Copy URL", icon: "doc.on.doc", filled: false) {
                model.copy(live, toast: $toast)
            }
            barButton("JSON", icon: "curlybraces", filled: false) {
                model.copyJSON(live, toast: $toast)
            }
            barButton("Replay", icon: "arrow.uturn.forward", filled: true) {
                model.replay(live, params: nil, toast: $toast)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 9)
        .padding(.bottom, 4)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) {
            Rectangle().fill(Palette.hairline.opacity(0.4)).frame(height: 0.5)
        }
    }

    private func barButton(_ title: String, icon: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .foregroundStyle(filled ? Color.white : Palette.wechat)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(filled ? Palette.wechat : Palette.wechat.opacity(0.12))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(Palette.wechat.opacity(filled ? 0 : 0.22), lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
    }
}
