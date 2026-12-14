import AppKit
import Foundation
import Security

/// Invoked once on explicit request during local setup. Never run at launch.
/// Only the whitelisted fields below are read. The old database stays closed.
enum Bootstrap {
    static func adopt() throws {
        let home = Preferences.home
        let path = home.appendingPathComponent("preferences.json")
        guard !FileManager.default.fileExists(atPath: path.path), !Vault.exists() else {
            throw TypeXError.problem("TypeX 已配置，跳过导入以免覆盖。")
        }
        let legacy = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Preferences/com.typewhisper.mac.plist")
        guard
            let settings = try PropertyListSerialization.propertyList(from: Data(contentsOf: legacy), format: nil)
                as? [String: Any]
        else {
            throw TypeXError.problem("旧版偏好不可读。")
        }
        var p = Preferences()
        if let id = settings["plugin.com.typewhisper.openrouter.selectedModel"] as? String,
            Preferences.validModel(id)
        {
            p.speechModel = id
        }
        if let id = settings["plugin.com.typewhisper.openrouter.selectedLLMModel"] as? String,
            Preferences.validModel(id)
        {
            p.writingModel = id
        }
        if let retention = settings["historyRetentionDays"] as? Int, [7, 30, 90, 0].contains(retention) {
            p.historyDays = retention
        }
        if let preserve = settings["preserveClipboard"] as? Bool { p.restoreClipboard = preserve }
        if let indicator = settings["indicatorStyle"] as? String { p.notch = indicator == "notch" }
        if let menu = settings["showMenuBarIcon"] as? Bool { p.menuBar = menu }
        if let data = settings["toggleHotkey"] as? Data,
            let values = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let code = values["keyCode"] as? UInt32, let flags = values["modifierFlags"] as? UInt32
        {
            let carbon: UInt32 =
                ((flags >> 20) & 1) * 256 + ((flags >> 17) & 1) * 512 + ((flags >> 19) & 1) * 2048
                + ((flags >> 18) & 1) * 4096
            if let shortcut = Shortcut.choices.first(where: { $0.code == code && $0.flags == carbon }) {
                p.shortcut = shortcut
            }
        }
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.typewhisper.mac.apikey.com.typewhisper.openrouter.api-key",
            kSecMatchLimit as String: kSecMatchLimitOne, kSecReturnData as String: true,
        ]
        var source: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &source)
        guard status == errSecSuccess, let bytes = source as? Data,
            let credential = String(data: bytes, encoding: .utf8), !credential.isEmpty
        else {
            throw TypeXError.problem("原钥匙串未授权或没有配置，未写入 TypeX。")
        }
        try Preferences.prepare(home)
        try Vault.save(credential, replace: false)
        guard try Vault.read() == credential else { throw TypeXError.problem("钥匙串校验失败。") }
        try p.store(at: home)
        let store = try History(at: home)
        let entries = try store.list()
        print(
            "TypeX keychain copy verified. Preferences match:", try Preferences.load(at: home) == p,
            "history rows:", entries.count)
        print(
            "Shortcut:", p.shortcut.display, "notch:", p.notch, "restore:", p.restoreClipboard, "menu:", p.menuBar,
            "retention:", p.historyDays)
    }
}
