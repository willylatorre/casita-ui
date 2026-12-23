import Foundation

struct Device: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let kind: String
    let available: Bool
    let on: Bool
    let brightness: Int?
}
struct DeviceResponse: Decodable { let devices: [Device] }
struct LightCommand: Encodable { let on: Bool; let brightness: Int? }
enum APIError: LocalizedError {
    case invalidURL, invalidResponse, status(Int)
    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Enter a valid HTTPS or local gateway URL."
        case .invalidResponse: return "Invalid gateway response."
        case .status(let code): return "Gateway returned HTTP \(code)."
        }
    }
}
struct CasitaAPI {
    let baseURL: URL
    let token: String
    private func request(_ path: String, method: String = "GET", body: Data? = nil) async throws -> Data {
        let url = baseURL.appendingPathComponent(path)
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 10
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else { throw APIError.status(http.statusCode) }
        return data
    }
    func devices() async throws -> [Device] {
        try JSONDecoder().decode(DeviceResponse.self, from: await request("v1/devices")).devices
    }
    func control(_ device: Device, on: Bool, brightness: Int? = nil) async throws {
        _ = try await request("v1/devices/\(device.id)/control", method: "POST",
                              body: JSONEncoder().encode(LightCommand(on: on, brightness: brightness)))
    }
}
