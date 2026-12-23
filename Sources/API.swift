import Foundation

struct Room: Codable, Identifiable { let id, name: String }
struct Catalog: Decodable {
    var rooms: [Room]
    var devices: [Device]
}
struct Device: Codable, Identifiable, Equatable {
    let id, name, kind: String
    var available: Bool
    var on: Bool?
    var brightness: Int?
    var value: Double?
    var unit, displayName, roomId: String?
    var favorite: Bool?
    var capabilities: [String]?
    var simulated: Bool?
    var playing: Bool?
    var status: String?
    var remainingMinutes: Int?
    var targetC: Double?
    var mode, fan, color: String?
    var motion: Bool?
    var lastRingAt: Double?

    var title: String { displayName ?? name }
    var supportsPower: Bool { capabilities?.contains("power") == true && on != nil }
    var symbol: String {
        switch kind {
        case "light": return "lamp.floor"
        case "switch": return "powerplug"
        case "temperature": return "thermometer.medium"
        case "humidity": return "drop"
        case "media": return id.contains("apple") ? "appletv" : "tv"
        case "climate": return "air.conditioner.horizontal"
        case "camera": return "web.camera"
        case "doorbell": return "bell"
        case "laundry": return "washer"
        case "battery": return "battery.75percent"
        default: return "square.grid.2x2"
        }
    }
    var detail: String {
        if !available { return "Offline" }
        if let value { return value.formatted(.number.precision(.fractionLength(0...1))) + (unit ?? "") }
        if kind == "doorbell" { return motion == true ? "Motion detected" : "No motion" }
        if kind == "laundry" { return status == "running" ? "\(remainingMinutes ?? 0) min left" : status?.capitalized ?? "Idle" }
        if on == false { return "Off" }
        if let brightness { return "\(brightness)%" }
        if let targetC { return "\(Int(targetC))°C" }
        if playing == true { return "Playing" }
        return on == true ? "On" : "Online"
    }
}
struct Reading: Decodable, Identifiable {
    let at, value: Double
    let unit: String?
    var id: String { "\(at)-\(unit ?? "")" }
    var date: Date { Date(timeIntervalSince1970: at / 1000) }
}
struct Rule: Codable, Identifiable {
    struct Trigger: Codable {
        var type: String
        var hour, minute: Int?
        var sensorId: String?
        var aboveC: Double?
    }
    struct Action: Codable { var type = "power"; var on: Bool }
    var id, name: String
    var enabled: Bool
    var trigger: Trigger
    var targetId: String
    var action: Action
    enum CodingKeys: String, CodingKey { case id, name, enabled, trigger, targetId, action }
}
struct CasitaAPI {
    let base: URL
    let token: String
    init(_ address: String, token: String) throws {
        guard let url = URL(string: address), let host = url.host, !host.isEmpty,
              url.scheme == "https" || (url.scheme == "http" && (host.hasSuffix(".local") || ["localhost","127.0.0.1"].contains(host))),
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
              !token.isEmpty else { throw APIError("Check the gateway address and access token.") }
        base = url
        self.token = token
    }
    func request(_ path: String, method: String = "GET", body: [String: Any]? = nil, query: [URLQueryItem] = []) -> URLRequest {
        var url = base.appendingPathComponent("v1").appendingPathComponent(path)
        if !query.isEmpty { url.append(queryItems: query) }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        req.httpMethod = method
        req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        return req
    }
    func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError("Invalid gateway response.") }
        guard (200..<300).contains(http.statusCode) else {
            let message = (try? JSONDecoder().decode([String:String].self, from: data))?["error"]
            throw APIError(message ?? "Gateway returned \(http.statusCode).")
        }
        return data
    }
    func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        try JSONDecoder().decode(T.self, from: await send(request(path, query: query)))
    }
    func catalog() async throws -> (Catalog, String) {
        struct Status: Decodable { let mode: String }
        let status: Status = try await get("status")
        let home: Catalog = try await get("home")
        return (home, status.mode)
    }
}
struct APIError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
