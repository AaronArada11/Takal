import Foundation
import Security

public protocol KeychainStoring: Sendable {
    func save(token: String, forKey key: String) throws
    func loadToken(forKey key: String) -> String?
    func deleteToken(forKey key: String)
}

public enum KeychainError: Error, LocalizedError, Sendable {
    case unexpectedStatus(OSStatus)

    public var errorDescription: String? {
        switch self {
        case .unexpectedStatus(let status):
            "Keychain operation failed with status \(status)."
        }
    }
}

public final class KeychainStore: KeychainStoring, @unchecked Sendable {
    private let service: String

    public init(service: String = "com.takal.app.auth") {
        self.service = service
    }

    public func save(token: String, forKey key: String) throws {
        let data = Data(token.utf8)
        deleteToken(forKey: key)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]

        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    public func loadToken(forKey key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    public func deleteToken(forKey key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)
    }
}

public final class InMemoryKeychainStore: KeychainStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: String] = [:]

    public init() {}

    public func save(token: String, forKey key: String) throws {
        lock.withLock { storage[key] = token }
    }

    public func loadToken(forKey key: String) -> String? {
        lock.withLock { storage[key] }
    }

    public func deleteToken(forKey key: String) {
        lock.withLock { _ = storage.removeValue(forKey: key) }
    }
}
