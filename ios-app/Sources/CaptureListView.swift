// language: Swift, file: CaptureListView.swift
// *rows are cards inside a plain List so swipe actions survive the styling*
import SwiftUI

struct RootView: View {
    @StateObject private var model = StoreModel()
    @State private var path = NavigationPath()
    @State private var toast: String?
    @State private var confirmClear = false

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                statsBar
                list
            }
            .background(Palette.canvas)
            .navigationTitle("Captures")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarContent }
            .navigationDestination(for: CaptureRecord.self) { rec in
                CaptureDetailView(record: rec, model: model)
            }
            .confirmationDialog("Delete every captured record?",
                                isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Delete all", role: .destructive) { model.clearAll() }
                Button("Keep", role: .cancel) {}
            }
        }
        .toast($toast)
        .tint(Palette.wechat)
    }

    // MARK: - header

    private var statsBar: some View {
        let stats = model.stats
        return HStack(spacing: 0) {
            statBlock(value: "\(stats.total)", label: "captured")
            divider
            statBlock(value: "\(stats.sources)", label: "callers")
            divider
            statBlock(value: "\(stats.pinned)", label: "pinned")
            divider
            relayToggle
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Palette.hairline.opacity(0.45)).frame(height: 0.5)
        }
    }

    private func statBlock(value: String, label: String) -> some View {
        VStack(spacing: 1) {
            Text(value)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)
                .contentTransition(.numericText())
            Text(label)
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                .textCase(.uppercase)
                .tracking(0.4)
                .foregroundStyle(Palette.muted)
        }
        .frame(maxWidth: .infinity)
    }

    private var divider: some View {
        Rectangle().fill(Palette.hairline.opacity(0.4)).frame(width: 0.5, height: 22)
    }

    private var relayToggle: some View {
        Button {
            model.setRelay(!model.relayEnabled)
            Haptic.tap()
            toast = model.relayEnabled ? "Relay on — URL forwarded after capture" : "Relay off"
        } label: {
            VStack(spacing: 3) {
                Image(systemName: model.relayEnabled ? "arrow.triangle.branch" : "arrow.uturn.forward.slash")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(model.relayEnabled ? Palette.wechat : Palette.muted)
                Text("relay")
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .textCase(.uppercase)
                    .foregroundStyle(model.relayEnabled ? Palette.wechat : Palette.muted)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    // MARK: - list

    private var list: some View {
        List {
            ForEach(model.sections) { section in
                Section {
                    ForEach(section.records) { rec in
                        CaptureRow(
                            record: rec,
                            onCopy: { model.copy(rec, toast: $toast) },
                            onTogglePin: { model.togglePin(rec) }
                        )
                        .contentShape(Rectangle())
                        .onTapGesture { path.append(rec) }
                        .listRowInsets(EdgeInsets(top: 4, leading: 14, bottom: 4, trailing: 14))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                withAnimation { model.delete(rec) }
                            } label: { Label("Delete", systemImage: "trash") }

                            Button {
                                model.togglePin(rec)
                            } label: {
                                Label(rec.pinned ? "Unpin" : "Pin",
                                      systemImage: rec.pinned ? "pin.slash" : "pin")
                            }
                            .tint(Palette.amber)
                        }
                        .contextMenu {
                            Button { model.copy(rec, toast: $toast) } label: {
                                Label("Copy URL", systemImage: "doc.on.doc")
                            }
                            Button { model.copyJSON(rec, toast: $toast) } label: {
                                Label("Copy JSON", systemImage: "curlybraces")
                            }
                            Button { model.replay(rec, params: nil, toast: $toast) } label: {
                                Label("Replay in WeChat", systemImage: "arrow.uturn.forward")
                            }
                            Divider()
                            Button { model.togglePin(rec) } label: {
                                Label(rec.pinned ? "Unpin" : "Pin",
                                      systemImage: rec.pinned ? "pin.slash" : "pin")
                            }
                            Button(role: .destructive) { model.delete(rec) } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                } header: {
                    Text(section.id.uppercased())
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .tracking(0.8)
                        .foregroundStyle(Palette.muted)
                        .padding(.leading, 4)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .searchable(text: $model.query,
                    placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "param, host or caller bundle id")
        .overlay { emptyState }
        .safeAreaInset(edge: .bottom) {
            pinnedFilter
        }
    }

    private var pinnedFilter: some View {
        HStack {
            Button {
                withAnimation { model.pinnedOnly.toggle() }
                Haptic.tap()
            } label: {
                Label(model.pinnedOnly ? "Pinned only" : "All captures",
                      systemImage: model.pinnedOnly ? "pin.fill" : "line.3.horizontal.decrease")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(model.pinnedOnly ? Palette.amber : Palette.muted)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Palette.hairline.opacity(0.5), lineWidth: 0.5))
            }
            .buttonStyle(.plain)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private var emptyState: some View {
        if model.items.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(Palette.wechat.opacity(0.7))
                Text("Nothing captured yet")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                Text("Open another app and hit its “share to WeChat” / login-with-WeChat button. The scheme, host and every query param land here.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 300)
            }
            .padding(28)
        } else if model.filtered.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(Palette.muted)
                Text("No record matches")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Palette.muted)
            }
        }
    }

    // MARK: - toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .navigationBarTrailing) {
            Menu {
                Button { model.copyAllJSON(toast: $toast) } label: {
                    Label("Copy all as JSON", systemImage: "curlybraces")
                }
                if let url = CaptureStore.shared.logURL {
                    ShareLink(item: url) {
                        Label("Export captures.jsonl", systemImage: "square.and.arrow.up")
                    }
                }
                Divider()
                Button(role: .destructive) { confirmClear = true } label: {
                    Label("Clear all", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
    }
}

// MARK: - row

struct CaptureRow: View {
    let record: CaptureRecord
    let onCopy: () -> Void
    let onTogglePin: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    SchemeBadge(scheme: record.scheme)
                    Text("\(record.host)\(record.path)")
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 0)
                }

                HStack(spacing: 5) {
                    Image(systemName: "app.dashed")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Palette.muted)
                    Text(record.sourceLabel)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                    Text("·").foregroundStyle(Palette.hairline)
                    Text(record.clockLabel)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Palette.muted)
                    if record.pinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(Palette.amber)
                    }
                }

                if !record.query.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(Array(record.orderedParams.prefix(2).enumerated()), id: \.offset) { _, pair in
                            ParamPill(key: pair.0, value: pair.1)
                        }
                        if record.query.count > 2 {
                            Text("+\(record.query.count - 2)")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(Palette.muted)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3.5)
                                .background(Color(uiColor: .tertiarySystemFill), in: Capsule())
                        }
                        Spacer(minLength: 0)
                    }
                }
            }

            CopyButton(action: onCopy)
                .padding(.top, 1)
        }
        .padding(11)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Palette.hairline.opacity(0.45), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.035), radius: 3, y: 1)
    }
}
