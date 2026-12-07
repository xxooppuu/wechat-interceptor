// language: Swift, file: CaptureStore.swift
// *JSONL append-only log in Documents; every mutation rewrites atomically*
import Foundation

final class CaptureStore {
    static let shared = CaptureStore()

    private let queue = DispatchQueue(label: "com.tencent.xin.capture", qos: .utility)
    private var _items: [CaptureRecord] = []
    private let fm = FileManager.default

    private(set) var logURL: URL!

    var forwardEnabled: Bool = false
    var forwardBundleID: String = ""
    private var lastForward: (url: String, at: Date)?
    var relayWindow: TimeInterval = 2.0

    // MARK: - lifecycle

    func bootstrap() {
        guard logURL == nil else { return }
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        logURL = docs.appendingPathComponent("captures.jsonl")
        if !fm.fileExists(atPath: logURL.path) {
            fm.createFile(atPath: logURL.path, contents: nil)
        }
        queue.sync { self._items = self.load_all() }
        notify()
    }

    var items: [CaptureRecord] { queue.sync { _items } }

    var stats: (total: Int, pinned: Int, sources: Int) {
        let list = items
        return (list.count,
                list.filter(\.pinned).count,
                Set(list.compactMap { $0.sourceApp }).count)
    }

    // MARK: - ingest

    func record(url: URL, via: String,
                sourceApp: String? = nil,
                annotation: String? = nil,
                options: [String: String] = [:]) {
        let rec = CaptureRecord.build(url: url, via: via,
                                      sourceApp: sourceApp,
                                      annotation: annotation,
                                      options: options)
        mutate { $0.append(rec) }
        maybe_forward(url: url, record: rec)
    }

    func record(userActivity: NSUserActivity, via: String) {
        guard let rec = CaptureRecord.build(userActivity: userActivity, via: via) else { return }
        mutate { $0.append(rec) }
    }

    // MARK: - mutations

    func clear() {
        mutate { $0.removeAll() }
    }

    func delete(id: String) {
        mutate { $0.removeAll { $0.id == id } }
    }

    func togglePin(id: String) {
        mutate { list in
            guard let i = list.firstIndex(where: { $0.id == id }) else { return }
            list[i].pinned.toggle()
        }
    }

    /// re-dispatch a captured URL, optionally with a replaced parameter set
    @discardableResult
    func replay(_ record: CaptureRecord, params: [(String, String)]? = nil) -> Bool {
        let urlString = params.map { record.urlString(with: $0) } ?? record.raw
        guard let url = URL(string: urlString) else { return false }

        queue.sync { lastForward = (url.absoluteString, Date()) }

        if !forwardBundleID.isEmpty, WXS_open_url_for_bundle(forwardBundleID, url) {
            return true
        }
        let opts: [AnyHashable: Any] = ["_WXSReplay": true]
        return WXS_open_sensitive_url(url, opts)
    }

    // MARK: - internals

    private func mutate(_ body: @escaping (inout [CaptureRecord]) -> Void) {
        queue.async {
            body(&self._items)
            self.flush()
            self.notify()
        }
    }

    private func notify() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .capturesDidChange, object: nil)
        }
    }

    private func flush() {
        let enc = JSONEncoder()
        let text = _items.compactMap { try? enc.encode($0) }
            .compactMap { String(data: $0, encoding: .utf8) }
            .joined(separator: "\n")
        try? (text.isEmpty ? "" : text + "\n").write(to: logURL, atomically: true, encoding: .utf8)
    }

    private func load_all() -> [CaptureRecord] {
        guard let text = try? String(contentsOf: logURL, encoding: .utf8) else { return [] }
        let dec = JSONDecoder()
        return text.split(separator: "\n").compactMap {
            try? dec.decode(CaptureRecord.self, from: Data($0.utf8))
        }
    }

    private func maybe_forward(url: URL, record rec: CaptureRecord) {
        queue.async {
            guard self.forwardEnabled else { return }
            let raw = url.absoluteString
            if let last = self.lastForward,
               last.url == raw,
               Date().timeIntervalSince(last.at) < self.relayWindow {
                return // our own bounce coming back
            }
            self.lastForward = (raw, Date())
            let target = self.forwardBundleID
            if !target.isEmpty, WXS_open_url_for_bundle(target, url) { return }
            let opts: [AnyHashable: Any] = ["UIApplicationLaunchOptionsSourceApplicationKey": target]
            WXS_open_sensitive_url(url, opts)
        }
    }
}

extension Notification.Name {
    static let capturesDidChange = Notification.Name("capturesDidChange")
}
