// language: Swift, file: CaptureRecord.swift
// *one record per inbound URL; backwards-compatible decode so old logs still load*
import Foundation

struct CaptureRecord: Codable, Identifiable, Hashable {
    let id: String
    let ts: String
    let via: String
    let scheme: String
    let host: String
    let path: String
    let query: [String: String]
    let rawQuery: String?
    let fragment: String?
    let sourceApp: String?
    let annotation: String?
    let options: [String: String]
    let raw: String
    var pinned: Bool

    init(id: String = UUID().uuidString,
         ts: String = ISO8601DateFormatter.wxs.string(from: Date()),
         via: String,
         scheme: String,
         host: String,
         path: String,
         query: [String: String],
         rawQuery: String?,
         fragment: String?,
         sourceApp: String?,
         annotation: String?,
         options: [String: String],
         raw: String,
         pinned: Bool = false) {
        self.id = id
        self.ts = ts
        self.via = via
        self.scheme = scheme
        self.host = host
        self.path = path
        self.query = query
        self.rawQuery = rawQuery
        self.fragment = fragment
        self.sourceApp = sourceApp
        self.annotation = annotation
        self.options = options
        self.raw = raw
        self.pinned = pinned
    }

    enum CodingKeys: String, CodingKey {
        case id, ts, via, scheme, host, path, query, rawQuery, fragment
        case sourceApp, annotation, options, raw, pinned
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id         = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        ts         = try c.decodeIfPresent(String.self, forKey: .ts) ?? ""
        via        = try c.decodeIfPresent(String.self, forKey: .via) ?? ""
        scheme     = try c.decodeIfPresent(String.self, forKey: .scheme) ?? ""
        host       = try c.decodeIfPresent(String.self, forKey: .host) ?? ""
        path       = try c.decodeIfPresent(String.self, forKey: .path) ?? ""
        query      = try c.decodeIfPresent([String: String].self, forKey: .query) ?? [:]
        rawQuery   = try c.decodeIfPresent(String.self, forKey: .rawQuery)
        fragment   = try c.decodeIfPresent(String.self, forKey: .fragment)
        sourceApp  = try c.decodeIfPresent(String.self, forKey: .sourceApp)
        annotation = try c.decodeIfPresent(String.self, forKey: .annotation)
        options    = try c.decodeIfPresent([String: String].self, forKey: .options) ?? [:]
        raw        = try c.decodeIfPresent(String.self, forKey: .raw) ?? ""
        pinned     = try c.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
    }

    // MARK: - presentation

    var date: Date {
        ISO8601DateFormatter.wxs.date(from: ts) ?? .distantPast
    }

    var clockLabel: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f.string(from: date)
    }

    var dayLabel: String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Today" }
        if cal.isDateInYesterday(date) { return "Yesterday" }
        let f = DateFormatter()
        f.dateFormat = "MMM d"
        return f.string(from: date)
    }

    var sourceLabel: String {
        guard let s = sourceApp, !s.isEmpty else { return "unknown caller" }
        return s.components(separatedBy: ".").last.map { $0.capitalized } ?? s
    }

    var target: String { "\(scheme)://\(host)\(path)" }

    /// original query order preserved, duplicates kept as `k#2`
    var orderedParams: [(String, String)] {
        guard let rawQuery, !rawQuery.isEmpty else {
            return query.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
        }
        var out: [(String, String)] = []
        for pair in rawQuery.split(separator: "&", omittingEmptySubsequences: true) {
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            let k = decode_component(String(parts[0]))
            let v = parts.count > 1 ? decode_component(String(parts[1])) : ""
            out.append((k, v))
        }
        return out
    }

    var queryText: String {
        orderedParams.map { "\($0.0)=\($0.1)" }.joined(separator: "&")
    }

    var jsonText: String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let d = try? enc.encode(self) else { return raw }
        return String(data: d, encoding: .utf8) ?? raw
    }

    var detailText: String {
        var out: [String] = []
        out.append("time       \(ts)")
        out.append("via        \(via)")
        out.append("target     \(target)")
        out.append("sourceApp  \(sourceApp ?? "-")")
        out.append("annotation \(annotation ?? "-")")
        if !options.isEmpty {
            out.append("options")
            for (k, v) in options.sorted(by: { $0.key < $1.key }) { out.append("  \(k) = \(v)") }
        }
        if !orderedParams.isEmpty {
            out.append("params")
            for (k, v) in orderedParams { out.append("  \(k) = \(v)") }
        }
        out.append("")
        out.append(raw)
        return out.joined(separator: "\n")
    }

    /// rebuild the URL with a replaced / injected parameter set
    func urlString(with params: [(String, String)]) -> String {
        guard var comps = URLComponents(string: raw) else {
            let base = "\(scheme)://\(host)\(path)"
            let q = params.map { "\($0.0)=\($0.1.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? $0.1)" }
                .joined(separator: "&")
            return q.isEmpty ? base : "\(base)?\(q)"
        }
        comps.queryItems = params.map { URLQueryItem(name: $0.0, value: $0.1) }
        return comps.url?.absoluteString ?? raw
    }

    static func build(url: URL,
                      via: String,
                      sourceApp: String?,
                      annotation: String?,
                      options: [String: String] = [:]) -> CaptureRecord {
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        return CaptureRecord(
            via: via,
            scheme: url.scheme ?? comps?.scheme ?? "",
            host: comps?.host ?? url.host ?? "",
            path: comps?.path ?? url.path,
            query: parse_query(comps?.percentEncodedQuery ?? comps?.query),
            rawQuery: comps?.percentEncodedQuery,
            fragment: comps?.fragment,
            sourceApp: sourceApp,
            annotation: annotation,
            options: options,
            raw: url.absoluteString
        )
    }

    static func build(userActivity: NSUserActivity, via: String) -> CaptureRecord? {
        guard let url = userActivity.webpageURL else { return nil }
        var opts: [String: String] = ["activityType": userActivity.activityType]
        if let t = userActivity.targetContentIdentifier { opts["targetContentIdentifier"] = t }
        if let ref = userActivity.referrerURL { opts["referrerURL"] = ref.absoluteString }
        return build(url: url, via: via,
                     sourceApp: userActivity.referrerURL?.absoluteString,
                     annotation: nil, options: opts)
    }
}

/// hand-rolled so `+` becomes a space and duplicate keys survive as `k`, `k#2`
func parse_query(_ raw: String?) -> [String: String] {
    guard let raw, !raw.isEmpty else { return [:] }
    var out: [String: String] = [:]
    for pair in raw.split(separator: "&", omittingEmptySubsequences: true) {
        let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
        let key = decode_component(String(parts[0]))
        let value = parts.count > 1 ? decode_component(String(parts[1])) : ""
        if out[key] == nil {
            out[key] = value
        } else {
            var n = 2
            while out["\(key)#\(n)"] != nil { n += 1 }
            out["\(key)#\(n)"] = value
        }
    }
    return out
}

func decode_component(_ s: String) -> String {
    let plus = s.replacingOccurrences(of: "+", with: " ")
    return plus.removingPercentEncoding ?? plus
}

extension ISO8601DateFormatter {
    static let wxs: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
}
