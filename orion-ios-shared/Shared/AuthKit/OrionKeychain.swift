// OrionKeychain.swift
// SharedKit - Secure Keychain wrapper for Orion app suite
//
// Provides shared credential storage across all Orion apps using
// the shared keychain access group: $(AppIdentifierPrefix)com.orion.shared

import Foundation
import Security
import LocalAuthentication

// MARK: - Keychain Access Group

/// The shared keychain access group for all Orion apps.
/// This allows Browser, Communication, Email, Tasks, Finance, and Dashboard
/// to share credentials seamlessly.
public enum OrionKeychainGroup {
    /// Shared across all Orion apps
    public static let shared = "com.orion.shared"

    /// App-specific (not shared)
    public static let appSpecific: String? = nil
}

// MARK: - Keychain Keys

/// Predefined keys for common credentials stored in the shared keychain.
public enum OrionKeychainKey: String {
    // Authentication
    case clerkSessionToken = "com.orion.clerk.sessionToken"
    case clerkUserId = "com.orion.clerk.userId"
    case clerkRefreshToken = "com.orion.clerk.refreshToken"

    // Gateway
    case gatewayAccessToken = "com.orion.gateway.accessToken"
    case gatewayRefreshToken = "com.orion.gateway.refreshToken"

    // Twilio
    case twilioChatToken = "com.orion.twilio.chatToken"
    case twilioVoiceToken = "com.orion.twilio.voiceToken"
    case twilioIdentity = "com.orion.twilio.identity"

    // Biometric-protected secrets
    case masterEncryptionKey = "com.orion.security.masterKey"
    case userPin = "com.orion.security.userPin"

    // App-specific (prefix with app name)
    case browserPasswords = "com.orion.browser.passwords"
    case financeCredentials = "com.orion.finance.credentials"
}

// MARK: - Keychain Error

public enum OrionKeychainError: Error, LocalizedError {
    case itemNotFound
    case duplicateItem
    case authenticationFailed
    case accessDenied
    case invalidData
    case encodingFailed
    case decodingFailed
    case unexpectedStatus(OSStatus)
    case biometricNotAvailable
    case biometricNotEnrolled
    case biometricLockout

    public var errorDescription: String? {
        switch self {
        case .itemNotFound:
            return "Keychain item not found"
        case .duplicateItem:
            return "Keychain item already exists"
        case .authenticationFailed:
            return "Authentication failed"
        case .accessDenied:
            return "Access denied to keychain"
        case .invalidData:
            return "Invalid keychain data"
        case .encodingFailed:
            return "Failed to encode data for keychain"
        case .decodingFailed:
            return "Failed to decode data from keychain"
        case .unexpectedStatus(let status):
            return "Keychain error: \(status)"
        case .biometricNotAvailable:
            return "Biometric authentication not available"
        case .biometricNotEnrolled:
            return "No biometric data enrolled"
        case .biometricLockout:
            return "Biometric authentication locked out"
        }
    }
}

// MARK: - Keychain Item Accessibility

public enum OrionKeychainAccessibility {
    /// Item is only accessible when device is unlocked
    case whenUnlocked

    /// Item is accessible after first unlock until reboot
    case afterFirstUnlock

    /// Item requires biometric authentication (Face ID / Touch ID)
    case biometricOnly

    /// Item requires biometric OR passcode
    case biometricOrPasscode

    var secAccessibility: CFString {
        switch self {
        case .whenUnlocked:
            return kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        case .afterFirstUnlock:
            return kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        case .biometricOnly, .biometricOrPasscode:
            return kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        }
    }

    var requiresBiometric: Bool {
        switch self {
        case .biometricOnly, .biometricOrPasscode:
            return true
        default:
            return false
        }
    }
}

// MARK: - OrionKeychain

/// Thread-safe keychain wrapper for the Orion app suite.
/// Uses the shared access group to enable credential sharing across apps.
public final class OrionKeychain: @unchecked Sendable {

    // MARK: - Singleton

    /// Shared instance using the shared Orion keychain group.
    public static let shared = OrionKeychain(accessGroup: OrionKeychainGroup.shared)

    // MARK: - Properties

    private let accessGroup: String?
    private let lock = NSLock()

    // MARK: - Initialization

    /// Initialize with a specific access group.
    /// - Parameter accessGroup: The keychain access group. Pass `nil` for app-specific storage.
    public init(accessGroup: String?) {
        self.accessGroup = accessGroup
    }

    // MARK: - String Storage

    /// Save a string to the keychain.
    /// - Parameters:
    ///   - value: The string to save
    ///   - key: The key to store under
    ///   - accessibility: Access control level
    public func set(_ value: String, forKey key: String, accessibility: OrionKeychainAccessibility = .afterFirstUnlock) throws {
        guard let data = value.data(using: .utf8) else {
            throw OrionKeychainError.encodingFailed
        }
        try set(data, forKey: key, accessibility: accessibility)
    }

    /// Save a string using a predefined key.
    public func set(_ value: String, forKey key: OrionKeychainKey, accessibility: OrionKeychainAccessibility = .afterFirstUnlock) throws {
        try set(value, forKey: key.rawValue, accessibility: accessibility)
    }

    /// Retrieve a string from the keychain.
    /// - Parameter key: The key to retrieve
    /// - Returns: The stored string, or nil if not found
    public func string(forKey key: String) throws -> String? {
        guard let data = try data(forKey: key) else {
            return nil
        }
        guard let string = String(data: data, encoding: .utf8) else {
            throw OrionKeychainError.decodingFailed
        }
        return string
    }

    /// Retrieve a string using a predefined key.
    public func string(forKey key: OrionKeychainKey) throws -> String? {
        try string(forKey: key.rawValue)
    }

    // MARK: - Data Storage

    /// Save data to the keychain.
    /// - Parameters:
    ///   - data: The data to save
    ///   - key: The key to store under
    ///   - accessibility: Access control level
    public func set(_ data: Data, forKey key: String, accessibility: OrionKeychainAccessibility = .afterFirstUnlock) throws {
        lock.lock()
        defer { lock.unlock() }

        // Delete existing item first
        try? delete(forKey: key)

        var query = baseQuery(forKey: key)
        query[kSecValueData as String] = data

        // Set accessibility
        if accessibility.requiresBiometric {
            var error: Unmanaged<CFError>?
            guard let access = SecAccessControlCreateWithFlags(
                kCFAllocatorDefault,
                accessibility.secAccessibility,
                accessibility == .biometricOnly ? .biometryCurrentSet : .userPresence,
                &error
            ) else {
                throw OrionKeychainError.authenticationFailed
            }
            query[kSecAttrAccessControl as String] = access
        } else {
            query[kSecAttrAccessible as String] = accessibility.secAccessibility
        }

        let status = SecItemAdd(query as CFDictionary, nil)

        switch status {
        case errSecSuccess:
            return
        case errSecDuplicateItem:
            throw OrionKeychainError.duplicateItem
        case errSecAuthFailed:
            throw OrionKeychainError.authenticationFailed
        default:
            throw OrionKeychainError.unexpectedStatus(status)
        }
    }

    /// Save data using a predefined key.
    public func set(_ data: Data, forKey key: OrionKeychainKey, accessibility: OrionKeychainAccessibility = .afterFirstUnlock) throws {
        try set(data, forKey: key.rawValue, accessibility: accessibility)
    }

    /// Retrieve data from the keychain.
    /// - Parameter key: The key to retrieve
    /// - Returns: The stored data, or nil if not found
    public func data(forKey key: String) throws -> Data? {
        lock.lock()
        defer { lock.unlock() }

        var query = baseQuery(forKey: key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        switch status {
        case errSecSuccess:
            return result as? Data
        case errSecItemNotFound:
            return nil
        case errSecAuthFailed:
            throw OrionKeychainError.authenticationFailed
        case errSecUserCanceled:
            throw OrionKeychainError.authenticationFailed
        default:
            throw OrionKeychainError.unexpectedStatus(status)
        }
    }

    /// Retrieve data using a predefined key.
    public func data(forKey key: OrionKeychainKey) throws -> Data? {
        try data(forKey: key.rawValue)
    }

    // MARK: - Codable Storage

    /// Save a Codable object to the keychain.
    /// - Parameters:
    ///   - value: The Codable object to save
    ///   - key: The key to store under
    ///   - accessibility: Access control level
    public func set<T: Encodable>(_ value: T, forKey key: String, accessibility: OrionKeychainAccessibility = .afterFirstUnlock) throws {
        let data = try JSONEncoder().encode(value)
        try set(data, forKey: key, accessibility: accessibility)
    }

    /// Save a Codable object using a predefined key.
    public func set<T: Encodable>(_ value: T, forKey key: OrionKeychainKey, accessibility: OrionKeychainAccessibility = .afterFirstUnlock) throws {
        try set(value, forKey: key.rawValue, accessibility: accessibility)
    }

    /// Retrieve a Codable object from the keychain.
    /// - Parameters:
    ///   - type: The type to decode
    ///   - key: The key to retrieve
    /// - Returns: The decoded object, or nil if not found
    public func object<T: Decodable>(_ type: T.Type, forKey key: String) throws -> T? {
        guard let data = try data(forKey: key) else {
            return nil
        }
        return try JSONDecoder().decode(type, from: data)
    }

    /// Retrieve a Codable object using a predefined key.
    public func object<T: Decodable>(_ type: T.Type, forKey key: OrionKeychainKey) throws -> T? {
        try object(type, forKey: key.rawValue)
    }

    // MARK: - Deletion

    /// Delete an item from the keychain.
    /// - Parameter key: The key to delete
    public func delete(forKey key: String) throws {
        lock.lock()
        defer { lock.unlock() }

        let query = baseQuery(forKey: key)
        let status = SecItemDelete(query as CFDictionary)

        switch status {
        case errSecSuccess, errSecItemNotFound:
            return
        default:
            throw OrionKeychainError.unexpectedStatus(status)
        }
    }

    /// Delete an item using a predefined key.
    public func delete(forKey key: OrionKeychainKey) throws {
        try delete(forKey: key.rawValue)
    }

    /// Delete all items in this keychain's access group.
    public func deleteAll() throws {
        lock.lock()
        defer { lock.unlock() }

        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword
        ]

        if let accessGroup = accessGroup {
            query[kSecAttrAccessGroup as String] = accessGroup
        }

        let status = SecItemDelete(query as CFDictionary)

        switch status {
        case errSecSuccess, errSecItemNotFound:
            return
        default:
            throw OrionKeychainError.unexpectedStatus(status)
        }
    }

    // MARK: - Existence Check

    /// Check if a key exists in the keychain.
    /// - Parameter key: The key to check
    /// - Returns: True if the key exists
    public func contains(key: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }

        var query = baseQuery(forKey: key)
        query[kSecReturnData as String] = false

        let status = SecItemCopyMatching(query as CFDictionary, nil)
        return status == errSecSuccess
    }

    /// Check if a predefined key exists.
    public func contains(key: OrionKeychainKey) -> Bool {
        contains(key: key.rawValue)
    }

    // MARK: - Private Helpers

    private func baseQuery(forKey key: String) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key,
            kSecAttrService as String: "com.orion"
        ]

        if let accessGroup = accessGroup {
            query[kSecAttrAccessGroup as String] = accessGroup
        }

        return query
    }
}

// MARK: - Biometric Authentication

extension OrionKeychain {

    /// Check if biometric authentication is available.
    public static var isBiometricAvailable: Bool {
        let context = LAContext()
        var error: NSError?
        return context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
    }

    /// Check if Face ID is the available biometric type.
    public static var isFaceIDAvailable: Bool {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return false
        }
        return context.biometryType == .faceID
    }

    /// Check if Touch ID is the available biometric type.
    public static var isTouchIDAvailable: Bool {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return false
        }
        return context.biometryType == .touchID
    }

    /// Authenticate with biometrics before accessing sensitive data.
    /// - Parameters:
    ///   - reason: The reason shown to the user
    ///   - completion: Called with success or failure
    public static func authenticateWithBiometrics(
        reason: String = "Authenticate to access your secure data",
        completion: @escaping (Result<Void, OrionKeychainError>) -> Void
    ) {
        let context = LAContext()
        var error: NSError?

        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            if let error = error {
                switch error.code {
                case LAError.biometryNotAvailable.rawValue:
                    completion(.failure(.biometricNotAvailable))
                case LAError.biometryNotEnrolled.rawValue:
                    completion(.failure(.biometricNotEnrolled))
                case LAError.biometryLockout.rawValue:
                    completion(.failure(.biometricLockout))
                default:
                    completion(.failure(.authenticationFailed))
                }
            } else {
                completion(.failure(.biometricNotAvailable))
            }
            return
        }

        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason) { success, error in
            DispatchQueue.main.async {
                if success {
                    completion(.success(()))
                } else {
                    completion(.failure(.authenticationFailed))
                }
            }
        }
    }

    /// Authenticate with biometrics (async version).
    @available(iOS 15.0, *)
    public static func authenticateWithBiometrics(reason: String = "Authenticate to access your secure data") async throws {
        try await withCheckedThrowingContinuation { continuation in
            authenticateWithBiometrics(reason: reason) { result in
                continuation.resume(with: result)
            }
        }
    }
}

// MARK: - Clerk Session Convenience

extension OrionKeychain {

    /// Store Clerk session credentials.
    /// - Parameters:
    ///   - sessionToken: The Clerk session token
    ///   - userId: The Clerk user ID
    ///   - refreshToken: Optional refresh token
    public func storeClerkSession(sessionToken: String, userId: String, refreshToken: String? = nil) throws {
        try set(sessionToken, forKey: .clerkSessionToken)
        try set(userId, forKey: .clerkUserId)
        if let refreshToken = refreshToken {
            try set(refreshToken, forKey: .clerkRefreshToken)
        }
    }

    /// Retrieve stored Clerk session.
    /// - Returns: Tuple of (sessionToken, userId, refreshToken?) or nil if not stored
    public func getClerkSession() throws -> (sessionToken: String, userId: String, refreshToken: String?)? {
        guard let sessionToken = try string(forKey: .clerkSessionToken),
              let userId = try string(forKey: .clerkUserId) else {
            return nil
        }
        let refreshToken = try? string(forKey: .clerkRefreshToken)
        return (sessionToken, userId, refreshToken)
    }

    /// Clear all Clerk session data.
    public func clearClerkSession() throws {
        try delete(forKey: .clerkSessionToken)
        try delete(forKey: .clerkUserId)
        try delete(forKey: .clerkRefreshToken)
    }

    /// Check if user is logged in (has Clerk session).
    public var isLoggedIn: Bool {
        contains(key: .clerkSessionToken) && contains(key: .clerkUserId)
    }
}

// MARK: - Twilio Token Convenience

extension OrionKeychain {

    /// Store Twilio tokens.
    /// - Parameters:
    ///   - chatToken: The Twilio chat token
    ///   - voiceToken: The Twilio voice token
    ///   - identity: The Twilio identity
    public func storeTwilioTokens(chatToken: String?, voiceToken: String?, identity: String) throws {
        try set(identity, forKey: .twilioIdentity)
        if let chatToken = chatToken {
            try set(chatToken, forKey: .twilioChatToken)
        }
        if let voiceToken = voiceToken {
            try set(voiceToken, forKey: .twilioVoiceToken)
        }
    }

    /// Retrieve stored Twilio tokens.
    public func getTwilioTokens() throws -> (chatToken: String?, voiceToken: String?, identity: String?)? {
        let identity = try? string(forKey: .twilioIdentity)
        let chatToken = try? string(forKey: .twilioChatToken)
        let voiceToken = try? string(forKey: .twilioVoiceToken)

        guard identity != nil || chatToken != nil || voiceToken != nil else {
            return nil
        }

        return (chatToken, voiceToken, identity)
    }

    /// Clear all Twilio tokens.
    public func clearTwilioTokens() throws {
        try delete(forKey: .twilioIdentity)
        try delete(forKey: .twilioChatToken)
        try delete(forKey: .twilioVoiceToken)
    }
}
