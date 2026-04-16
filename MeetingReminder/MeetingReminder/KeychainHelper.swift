//
//  KeychainHelper.swift
//  MeetingReminder
//
//  Created by Johan Rudelius on 2025-12-17.
//


import Security
import Foundation

class KeychainHelper {
    static let standard = KeychainHelper()
    private let service = "com.jrudelius.MeetingReminder" // Unique service name

    func save(_ data: Data, account: String) {
        let query = [
            kSecValueData: data,
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account
        ] as CFDictionary

        // Add or Update
        let status = SecItemAdd(query, nil)

        if status == errSecDuplicateItem {
            let query = [
                kSecClass: kSecClassGenericPassword,
                kSecAttrService: service,
                kSecAttrAccount: account
            ] as CFDictionary

            let attributesToUpdate = [kSecValueData: data] as CFDictionary
            SecItemUpdate(query, attributesToUpdate)
        }
    }

    func read(account: String) -> Data? {
        let query = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecReturnData: true
        ] as CFDictionary

        var result: AnyObject?
        SecItemCopyMatching(query, &result)

        return result as? Data
    }

    func delete(account: String) {
        let query = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account
        ] as CFDictionary

        SecItemDelete(query)
    }

    // String helpers
    func save(_ string: String, account: String) {
        if let data = string.data(using: .utf8) {
            save(data, account: account)
        }
    }

    func readString(account: String) -> String? {
        if let data = read(account: account) {
            return String(data: data, encoding: .utf8)
        }
        return nil
    }
}
