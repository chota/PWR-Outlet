import Foundation
import OutletCore
import Security

final class KeychainCredentialStore: PWRCredentialStoring {
    func load() -> PWRLogin? {
        var query = baseQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        guard let object = try? JSONDecoder().decode(StoredLogin.self, from: data) else { return nil }
        return PWRLogin(username: object.username, password: object.password)
    }

    func save(_ login: PWRLogin) throws {
        let data = try JSONEncoder().encode(StoredLogin(username: login.username, password: login.password))
        try forget()
        var query = baseQuery()
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainStoreError.saveFailed
        }
    }

    func forget() throws {
        let status = SecItemDelete(baseQuery() as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainStoreError.deleteFailed
        }
    }

    func storedAccessibility() -> String? {
        var query = baseQuery()
        query[kSecReturnAttributes as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let attributes = item as? [String: Any] else { return nil }
        return attributes[kSecAttrAccessible as String] as? String
    }

    private func baseQuery() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: PWRKeychainPolicy.service,
            kSecAttrAccount as String: PWRKeychainPolicy.account,
        ]
    }

    private struct StoredLogin: Codable {
        var username: String
        var password: String
    }
}

enum KeychainStoreError: Error {
    case saveFailed
    case deleteFailed
}
