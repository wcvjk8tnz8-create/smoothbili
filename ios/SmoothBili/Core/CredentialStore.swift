import Foundation
import Security
import SwiftUI

/// 登录凭据存 Keychain（不进 UserDefaults、不进 iCloud、不落文件）。
/// App 被卸载重装后 Keychain 仍可能保留，因此提供显式 logout 清理。
final class CredentialStore: ObservableObject {
    static let shared = CredentialStore()

    @Published private(set) var credential: Credential

    private let service = "com.smoothbili.ios.credential"
    private let account = "bilibili-login"

    private init() {
        self.credential = CredentialStore.read(service: service, account: account) ?? Credential()
    }

    var isLogin: Bool { credential.isLogin }

    func save(_ cred: Credential) {
        let data = try? JSONEncoder().encode(cred)
        guard let data else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let attrs: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = SecItemUpdate(query as CFDictionary, attrs as CFDictionary)
        if status == errSecItemNotFound {
            var add = query
            add.merge(attrs) { _, new in new }
            _ = SecItemAdd(add as CFDictionary, nil)
        }
        // 主线程调用（登录流程走 @MainActor）时同步更新，
        // 否则紧接着的 myInfo() 会读到旧的未登录凭据。
        // 后台调用仍切回主线程，保证 SwiftUI 刷新在正确线程。
        if Thread.isMainThread {
            self.credential = cred
        } else {
            DispatchQueue.main.async { self.credential = cred }
        }
    }

    func logout() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        UserDefaults.standard.removeObject(forKey: "smoothbili.buvidActivated")
        DispatchQueue.main.async { self.credential = Credential() }
    }

    private static func read(service: String, account: String) -> Credential? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return try? JSONDecoder().decode(Credential.self, from: data)
    }
}
