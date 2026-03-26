import Foundation
import Security
import Combine

struct SSHHost: Codable, Identifiable {
    var id = UUID()
    var name: String
    var host: String
    var port: Int
    var username: String
    var password: String
}

struct SSHConnection: Identifiable, Codable {
    var id = UUID()
    var name: String
    var host: String
    var port: String
    var username: String
    var password: String
}

class KeychainManager: ObservableObject {
    static let shared = KeychainManager()
    private let key = "tech.codebuddy.myterms.hosts"
    
    @Published var hosts: [SSHHost] = []
    
    init() {
        load()
    }
    
    func load() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess,
           let data = result as? Data,
           let decoded = try? JSONDecoder().decode([SSHHost].self, from: data) {
            hosts = decoded
        }
    }
    
    func save() {
        guard let data = try? JSONEncoder().encode(hosts) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)
        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key,
            kSecValueData as String: data
        ]
        SecItemAdd(attributes as CFDictionary, nil)
    }
    
    func addHost(_ host: SSHHost) {
        hosts.append(host)
        save()
    }
    
    func removeHost(id: UUID) {
        hosts.removeAll { $0.id == id }
        save()
    }
    
    func getHost(name: String) -> SSHHost? {
        hosts.first { $0.name.lowercased() == name.lowercased() }
    }
}
