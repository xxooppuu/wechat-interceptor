// language: Swift, file: StoreModel.swift
// *SwiftUI projection of CaptureStore; newest first, sections by day*
import Foundation
import SwiftUI
import Combine

// MARK: - section model

struct DaySection: Identifiable {
    let id: String
    let records: [CaptureRecord]
}

// MARK: - store projection

final class StoreModel: ObservableObject {

    @Published private(set) var items: [CaptureRecord] = []
    @Published var query: String = ""
    @Published var pinnedOnly: Bool = false
    @Published var relayEnabled: Bool = false {
        didSet { CaptureStore.shared.forwardEnabled = relayEnabled }
    }

    private var observer: NSObjectProtocol?

    init() {
        CaptureStore.shared.bootstrap()
        relayEnabled = UserDefaults.standard.bool(forKey: "relayEnabled")
        CaptureStore.shared.forwardEnabled = relayEnabled
        reload()

        observer = NotificationCenter.default.addObserver(
            forName: .capturesDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.async { self?.reload() }
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    func reload() {
        items = CaptureStore.shared.items.reversed()
    }

    var stats: (total: Int, pinned: Int, sources: Int) { CaptureStore.shared.stats }

    var filtered: [CaptureRecord] {
        var out = items
        if pinnedOnly { out = out.filter(\.pinned) }
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return out }
        return out.filter { rec in
            if rec.raw.localizedCaseInsensitiveContains(needle) { return true }
            if rec.target.localizedCaseInsensitiveContains(needle) { return true }
            if let s = rec.sourceApp, s.localizedCaseInsensitiveContains(needle) { return true }
            return rec.query.contains {
                $0.key.localizedCaseInsensitiveContains(needle) ||
                $0.value.localizedCaseInsensitiveContains(needle)
            }
        }
    }

    /// grouped newest-first, sections labelled Today / Yesterday / Jul 3
    var sections: [DaySection] {
        var order: [String] = []
        var buckets: [String: [CaptureRecord]] = [:]
        for rec in filtered {
            let day = rec.dayLabel
            if buckets[day] == nil { order.append(day); buckets[day] = [] }
            buckets[day]?.append(rec)
        }
        return order.map { DaySection(id: $0, records: buckets[$0] ?? []) }
    }

    // actions

    func copy(_ rec: CaptureRecord, toast: Binding<String?>) {
        Clip.copy(rec.raw, toast: toast, label: "URL copied")
    }

    func copyJSON(_ rec: CaptureRecord, toast: Binding<String?>) {
        Clip.copy(rec.jsonText, toast: toast, label: "JSON copied")
    }

    func copyAllJSON(toast: Binding<String?>) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let text = (try? enc.encode(items)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        Clip.copy(text, toast: toast, label: "All \(items.count) records copied")
    }

    func delete(_ rec: CaptureRecord) {
        CaptureStore.shared.delete(id: rec.id)
    }

    func togglePin(_ rec: CaptureRecord) {
        Haptic.tap()
        CaptureStore.shared.togglePin(id: rec.id)
    }

    func replay(_ rec: CaptureRecord, params: [(String, String)]?, toast: Binding<String?>) {
        let ok = CaptureStore.shared.replay(rec, params: params)
        if ok {
            Haptic.success()
            toast.wrappedValue = params == nil ? "Replayed" : "Replayed with edits"
        } else {
            Haptic.warn()
            toast.wrappedValue = "LaunchServices refused"
        }
    }

    func clearAll() {
        CaptureStore.shared.clear()
    }

    func setRelay(_ on: Bool) {
        relayEnabled = on
        UserDefaults.standard.set(on, forKey: "relayEnabled")
    }
}
