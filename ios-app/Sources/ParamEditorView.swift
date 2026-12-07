// language: Swift, file: ParamEditorView.swift
// *edit the payload, watch the URL rebuild live, fire it at WeChat*
import SwiftUI

struct ParamEditorView: View {
    let record: CaptureRecord
    let onReplay: ([(String, String)]) -> Void
    let onCopy: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var rows: [EditRow]
    @State private var toast: String?

    struct EditRow: Identifiable {
        let id = UUID()
        var key: String
        var value: String
    }

    init(record: CaptureRecord,
         onReplay: @escaping ([(String, String)]) -> Void,
         onCopy: @escaping (String) -> Void) {
        self.record = record
        self.onReplay = onReplay
        self.onCopy = onCopy
        _rows = State(initialValue: record.orderedParams.map { EditRow(key: $0.0, value: $0.1) })
    }

    private var pairs: [(String, String)] {
        rows.filter { !$0.key.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { ($0.key, $0.value) }
    }

    private var previewURL: String { record.urlString(with: pairs) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach($rows) { $row in
                        VStack(spacing: 5) {
                            TextField("key", text: $row.key)
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                            TextField("value", text: $row.value, axis: .vertical)
                                .font(.system(size: 12, design: .monospaced))
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                                .lineLimit(1...4)
                        }
                        .padding(.vertical, 2)
                    }
                    .onDelete { idx in rows.remove(atOffsets: idx) }

                    Button {
                        rows.append(EditRow(key: "", value: ""))
                        Haptic.tap()
                    } label: {
                        Label("Add parameter", systemImage: "plus.circle.fill")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                    }
                } header: {
                    Text("Payload")
                } footer: {
                    Text("Swipe a line to delete. Cleared keys are dropped from the replay URL.")
                }

                Section("Result") {
                    HStack(alignment: .top, spacing: 8) {
                        MonoText(text: previewURL, size: 11)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        CopyButton(size: 28) {
                            onCopy(previewURL)
                            withAnimation { toast = "URL copied" }
                        }
                    }
                    .padding(.vertical, 3)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.canvas)
            .navigationTitle("Edit payload")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        onReplay(pairs)
                        dismiss()
                    } label: {
                        Text("Replay").font(.system(size: 14, weight: .bold, design: .rounded))
                    }
                    .disabled(pairs.isEmpty)
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.muted)
                    Text("\(pairs.count) params · target \(record.scheme)://\(record.host)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Palette.muted)
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial)
            }
        }
        .toast($toast)
        .tint(Palette.wechat)
    }
}
