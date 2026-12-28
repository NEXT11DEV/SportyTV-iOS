import Foundation

enum APIError: Error {
    case status(Int)
}

enum API {

    /// العنوان يُقرأ من Info.plist (SPTV_API_BASE) — بدّله بأي وقت بدون لمس الكود.
    static var base: String {
        let v = (Bundle.main.object(forInfoDictionaryKey: "SPTV_API_BASE") as? String) ?? ""
        let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasSuffix("/") { return String(t.dropLast()) }
        return t
    }

    private static var deviceHeader: String? {
        if let v = Keychain.get("sptv_device_id"), !v.isEmpty { return v }
        return UserDefaults.standard.string(forKey: "sptv_device_id")
    }

    static func request(
        _ method: String,
        _ path: String,
        body: [String: Any]? = nil,
        headers: [String: String] = [:],
        timeout: TimeInterval = 20
    ) async throws -> Data {
        guard let url = URL(string: base + path) else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = timeout
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let b = body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: b)
        }
        for (k, v) in headers {
            req.setValue(v, forHTTPHeaderField: k)
        }
        if let code = Keychain.get("sptv_lic"), !code.isEmpty {
            req.setValue(code, forHTTPHeaderField: "x-sptv-code")
        }
        if let d = deviceHeader, !d.isEmpty {
            req.setValue(d, forHTTPHeaderField: "x-sptv-device")
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
            throw APIError.status(http.statusCode)
        }
        return data
    }

    static func get<T: Decodable>(_ path: String) async throws -> T {
        let data = try await request("GET", path)
        return try JSONDecoder().decode(T.self, from: data)
    }

    static func send<T: Decodable>(_ method: String, _ path: String, body: [String: Any]) async throws -> T {
        let data = try await request(method, path, body: body)
        return try JSONDecoder().decode(T.self, from: data)
    }

    /// طلب بدون نوع راجع (للتراخيص).
    static func raw(_ method: String, _ path: String, body: [String: Any]? = nil) async throws -> [String: Any] {
        let data = try await request(method, path, body: body)
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return obj
        }
        return [:]
    }
}
