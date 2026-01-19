// OrionAuthKit.swift
// SharedKit - Unified authentication manager for all Orion apps
//
// Provides:
// - Silent sign-in using shared Keychain across apps
// - Unified session management
// - App lock (Face ID / Touch ID) support
// - Sign out everywhere capability

import Foundation
import LocalAuthentication
import Combine

// MARK: - Auth State

/// Authentication state for the Orion app
public enum OrionAuthState: Equatable, Sendable {
    /// Initial state, checking for existing session
    case unknown

    /// User is signed out, needs to authenticate
    case signedOut

    /// User is signed in
    case signedIn(userId: String)

    /// App is locked (requires biometric/passcode to unlock)
    case locked

    /// Authentication is in progress
    case authenticating

    /// Error occurred during authentication
    case error(String)

    public static func == (lhs: OrionAuthState, rhs: OrionAuthState) -> Bool {
        switch (lhs, rhs) {
        case (.unknown, .unknown),
             (.signedOut, .signedOut),
             (.locked, .locked),
             (.authenticating, .authenticating):
            return true
        case let (.signedIn(lhsId), .signedIn(rhsId)):
            return lhsId == rhsId
        case let (.error(lhsMsg), .error(rhsMsg)):
            return lhsMsg == rhsMsg
        default:
            return false
        }
    }
}

// MARK: - Session Model

/// Stored session data for cross-app authentication
public struct OrionSession: Codable, Sendable {
    public let userId: String
    public let sessionToken: String
    public let refreshToken: String?
    public let expiresAt: Date?
    public let sourceApp: String
    public let createdAt: Date

    public init(
        userId: String,
        sessionToken: String,
        refreshToken: String? = nil,
        expiresAt: Date? = nil,
        sourceApp: String = OrionClerkConfig.sourceApp
    ) {
        self.userId = userId
        self.sessionToken = sessionToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
        self.sourceApp = sourceApp
        self.createdAt = Date()
    }

    /// Check if session has expired
    public var isExpired: Bool {
        guard let expiresAt = expiresAt else {
            return false // No expiry set, consider valid
        }
        return Date() >= expiresAt
    }

    /// Check if session needs refresh (within 5 minutes of expiry)
    public var needsRefresh: Bool {
        guard let expiresAt = expiresAt else {
            return false
        }
        let refreshBuffer: TimeInterval = 5 * 60 // 5 minutes
        return Date() >= expiresAt.addingTimeInterval(-refreshBuffer)
    }
}

// MARK: - Auth Kit

/// Unified authentication manager for Orion apps.
///
/// Uses shared Keychain to enable cross-app authentication:
/// - Sign in once, use everywhere
/// - Sign out from one app signs out everywhere
/// - Optional per-app biometric lock
///
/// Usage:
/// ```swift
/// @main
/// struct MyApp: App {
///     @StateObject private var auth = OrionAuthKit.shared
///
///     var body: some Scene {
///         WindowGroup {
///             RootView()
///                 .task { await auth.bootstrap() }
///                 .environmentObject(auth)
///         }
///     }
/// }
/// ```
@MainActor
public final class OrionAuthKit: ObservableObject {

    // MARK: - Singleton

    /// Shared instance for the current app
    public static let shared = OrionAuthKit()

    // MARK: - Published State

    /// Current authentication state
    @Published public private(set) var state: OrionAuthState = .unknown

    /// Current session if signed in
    @Published public private(set) var session: OrionSession?

    /// Whether authentication is in progress
    @Published public private(set) var isLoading: Bool = false

    /// Last error message
    @Published public private(set) var lastError: String?

    // MARK: - Configuration

    /// Whether app lock (biometric) is enabled for this app
    @Published public var isAppLockEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isAppLockEnabled, forKey: appLockKey)
        }
    }

    // MARK: - Private Properties

    private let keychain = OrionKeychain.shared
    private let sessionKey = "com.orion.auth.session"
    private let appLockKey = "com.orion.auth.appLock.\(OrionClerkConfig.sourceApp)"

    /// Delegate for handling Clerk SDK integration
    public weak var delegate: OrionAuthKitDelegate?

    // MARK: - Initialization

    private init() {
        self.isAppLockEnabled = UserDefaults.standard.bool(forKey: appLockKey)
    }

    // MARK: - Bootstrap

    /// Initialize authentication state at app launch.
    /// Call this from your App's `.task` modifier.
    ///
    /// This will:
    /// 1. Check for app lock requirement
    /// 2. Attempt silent sign-in from shared Keychain
    /// 3. Validate and refresh session if needed
    public func bootstrap() async {
        guard state == .unknown else {
            return // Already bootstrapped
        }

        isLoading = true
        defer { isLoading = false }

        // Step 1: Check app lock
        if isAppLockEnabled {
            let unlocked = await requireAppUnlock()
            if !unlocked {
                state = .locked
                return
            }
        }

        // Step 2: Try silent restore from shared Keychain
        await silentRestore()
    }

    /// Attempt to restore session from shared Keychain
    public func silentRestore() async {
        isLoading = true
        defer { isLoading = false }

        do {
            // Load session from shared Keychain
            guard let storedSession: OrionSession = try keychain.object(OrionSession.self, forKey: sessionKey) else {
                state = .signedOut
                return
            }

            // Check if session is expired
            if storedSession.isExpired {
                // Try to refresh
                if let refreshed = await refreshSession(storedSession) {
                    self.session = refreshed
                    state = .signedIn(userId: refreshed.userId)
                } else {
                    // Refresh failed, clear session
                    try? keychain.delete(forKey: sessionKey)
                    state = .signedOut
                }
                return
            }

            // Check if session needs refresh (approaching expiry)
            if storedSession.needsRefresh {
                // Refresh in background, but use current session
                self.session = storedSession
                state = .signedIn(userId: storedSession.userId)

                Task {
                    if let refreshed = await refreshSession(storedSession) {
                        await MainActor.run {
                            self.session = refreshed
                        }
                    }
                }
                return
            }

            // Session is valid
            self.session = storedSession
            state = .signedIn(userId: storedSession.userId)

        } catch {
            lastError = error.localizedDescription
            state = .signedOut
        }
    }

    // MARK: - Sign In

    /// Call after successful interactive sign-in to store session.
    /// This stores the session in the shared Keychain so other apps can use it.
    ///
    /// - Parameters:
    ///   - userId: The Clerk user ID
    ///   - sessionToken: The session token (JWT)
    ///   - refreshToken: Optional refresh token
    ///   - expiresAt: Optional token expiry date
    public func onSignInSuccess(
        userId: String,
        sessionToken: String,
        refreshToken: String? = nil,
        expiresAt: Date? = nil
    ) {
        let newSession = OrionSession(
            userId: userId,
            sessionToken: sessionToken,
            refreshToken: refreshToken,
            expiresAt: expiresAt
        )

        do {
            // Store in shared Keychain
            try keychain.set(newSession, forKey: sessionKey)

            // Also store in legacy keys for compatibility
            try keychain.storeClerkSession(
                sessionToken: sessionToken,
                userId: userId,
                refreshToken: refreshToken
            )

            self.session = newSession
            state = .signedIn(userId: userId)
            lastError = nil

        } catch {
            lastError = "Failed to save session: \(error.localizedDescription)"
            // Still consider signed in for this session
            self.session = newSession
            state = .signedIn(userId: userId)
        }
    }

    // MARK: - Sign Out

    /// Sign out from all Orion apps (clears shared Keychain).
    public func signOutEverywhere() async {
        isLoading = true
        defer { isLoading = false }

        // Notify delegate to perform Clerk sign-out
        await delegate?.signOutFromClerk()

        // Clear shared Keychain
        do {
            try keychain.delete(forKey: sessionKey)
            try keychain.clearClerkSession()
        } catch {
            lastError = "Failed to clear session: \(error.localizedDescription)"
        }

        session = nil
        state = .signedOut
    }

    /// Sign out from this app only (keeps session for other apps).
    /// Useful when user wants to lock this specific app.
    public func signOutThisApp() {
        session = nil
        state = .signedOut
        // Note: Shared Keychain session remains for other apps
    }

    // MARK: - Session Refresh

    /// Refresh the session token
    private func refreshSession(_ session: OrionSession) async -> OrionSession? {
        guard let refreshToken = session.refreshToken else {
            return nil
        }

        // Delegate to Clerk SDK for actual refresh
        guard let refreshed = await delegate?.refreshClerkSession(refreshToken: refreshToken) else {
            return nil
        }

        // Store refreshed session
        do {
            try keychain.set(refreshed, forKey: sessionKey)
            try keychain.storeClerkSession(
                sessionToken: refreshed.sessionToken,
                userId: refreshed.userId,
                refreshToken: refreshed.refreshToken
            )
        } catch {
            print("Failed to store refreshed session: \(error)")
        }

        return refreshed
    }

    // MARK: - App Lock

    /// Require biometric/passcode to unlock the app.
    /// - Returns: True if unlocked successfully
    public func requireAppUnlock() async -> Bool {
        let context = LAContext()
        context.localizedCancelTitle = "Cancel"

        var error: NSError?

        // Check if biometrics available
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // No authentication available, allow access
            return true
        }

        return await withCheckedContinuation { continuation in
            context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: "Unlock \(OrionClerkConfig.sourceApp.capitalized)"
            ) { success, error in
                continuation.resume(returning: success)
            }
        }
    }

    /// Unlock the app after it was locked.
    public func unlockApp() async {
        guard state == .locked else { return }

        let unlocked = await requireAppUnlock()
        if unlocked {
            // Resume normal bootstrap
            await silentRestore()
        }
    }

    // MARK: - Token Access

    /// Get the current session token for API calls.
    /// Automatically refreshes if needed.
    public func getSessionToken() async -> String? {
        guard let session = session else {
            return nil
        }

        // Check if needs refresh
        if session.needsRefresh, let refreshed = await refreshSession(session) {
            self.session = refreshed
            return refreshed.sessionToken
        }

        return session.sessionToken
    }

    /// Get the current user ID
    public var currentUserId: String? {
        session?.userId
    }

    /// Check if user is signed in
    public var isSignedIn: Bool {
        if case .signedIn = state {
            return true
        }
        return false
    }
}

// MARK: - Delegate Protocol

/// Delegate for handling Clerk SDK integration.
/// Implement this in your app to connect OrionAuthKit with your Clerk SDK usage.
public protocol OrionAuthKitDelegate: AnyObject, Sendable {

    /// Sign out from Clerk SDK
    func signOutFromClerk() async

    /// Refresh the Clerk session using refresh token
    /// - Parameter refreshToken: The refresh token
    /// - Returns: New session if successful, nil otherwise
    func refreshClerkSession(refreshToken: String) async -> OrionSession?
}

// MARK: - Default Delegate (No-op)

/// Default delegate that does nothing.
/// Replace with your Clerk SDK integration.
public final class OrionAuthKitDefaultDelegate: OrionAuthKitDelegate, @unchecked Sendable {
    public init() {}

    public func signOutFromClerk() async {
        // Override in your app to call Clerk.shared.signOut() or equivalent
    }

    public func refreshClerkSession(refreshToken: String) async -> OrionSession? {
        // Override in your app to call Clerk.shared.session?.refresh() or equivalent
        return nil
    }
}

// MARK: - SwiftUI Integration

#if canImport(SwiftUI)
import SwiftUI

/// Environment key for OrionAuthKit
private struct OrionAuthKitKey: EnvironmentKey {
    @MainActor static let defaultValue: OrionAuthKit = .shared
}

extension EnvironmentValues {
    public var orionAuth: OrionAuthKit {
        get { self[OrionAuthKitKey.self] }
        set { self[OrionAuthKitKey.self] = newValue }
    }
}

/// View modifier for auth-gated content
public struct OrionAuthGate<SignedInContent: View, SignedOutContent: View>: View {
    @EnvironmentObject private var auth: OrionAuthKit

    let signedInContent: () -> SignedInContent
    let signedOutContent: () -> SignedOutContent

    public init(
        @ViewBuilder signedIn: @escaping () -> SignedInContent,
        @ViewBuilder signedOut: @escaping () -> SignedOutContent
    ) {
        self.signedInContent = signedIn
        self.signedOutContent = signedOut
    }

    public var body: some View {
        switch auth.state {
        case .unknown, .authenticating:
            ProgressView("Loading...")
        case .locked:
            LockedView()
        case .signedOut, .error:
            signedOutContent()
        case .signedIn:
            signedInContent()
        }
    }
}

/// Simple locked view - customize in your app
private struct LockedView: View {
    @EnvironmentObject private var auth: OrionAuthKit

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "lock.fill")
                .font(.system(size: 60))
                .foregroundStyle(.secondary)

            Text("App Locked")
                .font(.title2)

            Button("Unlock") {
                Task {
                    await auth.unlockApp()
                }
            }
            .buttonStyle(.borderedProminent)
        }
    }
}
#endif
