import Foundation
import UIKit
import Darwin
import MachO
import Security

// MARK: - Keychain (نحفظ كود الترخيص هنا بدل UserDefaults)

enum Keychain {
    private static let service = "com.xtvbox.app.store"

    static func set(_ value: String, for key: String) {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(_ key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var out: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &out)
        guard status == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func remove(_ key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)
    }
}

// MARK: - فحص سلامة التطبيق (يمنع النسخ المعدّلة والمشاركة)

@MainActor
enum Integrity {

    static let expectedBundle = "com.xtvbox.app"

    static func isJailbroken() -> Bool {
        let paths = [
            "/Applications/Cydia.app",
            "/Applications/Sileo.app",
            "/Applications/Zebra.app",
            "/Applications/Unc0ver.app",
            "/Library/MobileSubstrate/MobileSubstrate.dylib",
            "/usr/sbin/sshd",
            "/usr/bin/ssh",
            "/bin/bash",
            "/etc/apt",
            "/private/var/lib/apt",
            "/var/jb/Applications/Sileo.app",
            "/var/jb/usr/bin/ssh"
        ]
        for p in paths where FileManager.default.fileExists(atPath: p) {
            return true
        }
        if let url = URL(string: "cydia://package/com.example.package"),
           UIApplication.shared.canOpenURL(url) {
            return true
        }
        // محاولة كتابة خارج الصندوق المخصص للتطبيق
        let probe = "/private/sptv_probe_\(UUID().uuidString)"
        do {
            try "x".write(toFile: probe, atomically: true, encoding: .utf8)
            try? FileManager.default.removeItem(atPath: probe)
            return true
        } catch {
            return false
        }
    }

    static func isDebugged() -> Bool {
        var info = kinfo_proc()
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        var size = MemoryLayout<kinfo_proc>.stride
        let res = sysctl(&mib, UInt32(mib.count), &info, &size, nil, 0)
        guard res == 0 else { return false }
        let tracedFlag: Int32 = 0x00080000 // P_TRACED
        return (info.kp_proc.p_flag & tracedFlag) != 0
    }

    static func isHooked() -> Bool {
        let count = _dyld_image_count()
        if count > 0 {
            for i in 0..<count {
                if let cname = _dyld_get_image_name(i) {
                    let name = String(cString: cname).lowercased()
                    if name.contains("frida") || name.contains("cycript") ||
                        name.contains("sslkill") || name.contains("flexloader") {
                        return true
                    }
                }
            }
        }
        if dlopen("/usr/lib/frida/frida-agent.dylib", RTLD_LAZY) != nil { return true }
        return false
    }

    static func bundleOK() -> Bool {
        guard let bid = Bundle.main.bundleIdentifier, bid == expectedBundle else { return false }
        // قفل صارم: ما يشتغل التطبيق إذا تغيّر الـ Bundle ID عن الرسمي
        guard let exe = Bundle.main.executablePath else { return false }
        if !FileManager.default.fileExists(atPath: exe) { return false }
        if Bundle.main.infoDictionary?["CFBundleShortVersionString"] == nil { return false }
        return true
    }

    /// يرجّع سبب الشك أو nil إذا كلشي طبيعي.
    static func tamperReason() -> String? {
        if !bundleOK() { return "bundle" }
        if isJailbroken() { return "jailbreak" }
        if isHooked() { return "hook" }
        if isDebugged() { return "debug" }
        return nil
    }
}
