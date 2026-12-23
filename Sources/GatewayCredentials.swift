import Foundation
import Security

struct GatewayCredentials: Codable {
    let address: String
    let token: String
}

struct CredentialVault {
    // One item keeps the URL and token together, even if the user edits
    // the connection form or switches to another gateway.
    private let service: String
    init(service: String = "com.casita.home.gateway") { self.service = service }

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: "connection",
         kSecAttrSynchronizable as String: false]
    }

    func load() throws -> GatewayCredentials? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else {
            throw APIError("Could not read the saved gateway credentials.")
        }
        return try JSONDecoder().decode(GatewayCredentials.self, from: data)
    }

    func save(_ credentials: GatewayCredentials) throws {
        let updates: [String: Any] = [
            kSecValueData as String: try JSONEncoder().encode(credentials),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        var status = SecItemUpdate(query as CFDictionary, updates as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            item.merge(updates) { _, new in new }
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else {
            throw APIError("Could not save the gateway credentials.")
        }
    }

    func remove() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw APIError("Could not remove the saved gateway credentials.")
        }
    }
}
