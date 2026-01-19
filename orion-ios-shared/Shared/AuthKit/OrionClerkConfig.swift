// OrionClerkConfig.swift
// SharedKit - Unified Clerk configuration for all Orion apps
//
// All iOS apps share one Clerk tenant per environment (dev/staging/prod).
// This enables cross-app authentication while keeping experiences separate.

import Foundation

// MARK: - Environment

/// Orion deployment environment
public enum OrionEnvironment: String, Sendable {
    case development = "dev"
    case staging = "staging"
    case production = "prod"

    /// Current environment based on build configuration
    public static var current: OrionEnvironment {
        #if DEBUG
        return .development
        #else
        // Check for staging override in Info.plist
        if let envString = Bundle.main.object(forInfoDictionaryKey: "ORION_ENV") as? String,
           let env = OrionEnvironment(rawValue: envString) {
            return env
        }
        return .production
        #endif
    }
}

// MARK: - Clerk Configuration

/// Unified Clerk configuration for all Orion iOS apps.
///
/// Usage:
/// 1. Add ORION_CLERK_PUBLISHABLE_KEY to your app's Info.plist
/// 2. Configure different values per build configuration (Debug/Release)
/// 3. Call `OrionClerkConfig.publishableKey` to get the current key
///
/// Example Info.plist configuration:
/// ```xml
/// <key>ORION_CLERK_PUBLISHABLE_KEY</key>
/// <string>$(ORION_CLERK_PUBLISHABLE_KEY)</string>
/// ```
public enum OrionClerkConfig {

    // MARK: - Keys

    /// The Clerk publishable key for the current environment.
    /// This key is shared across all Orion apps for a given environment.
    ///
    /// - Important: Configure this in your app's Info.plist, NOT in code.
    ///   Use build configuration variables to set different keys per environment.
    public static var publishableKey: String {
        // Try Info.plist first (preferred)
        if let key = Bundle.main.object(forInfoDictionaryKey: "ORION_CLERK_PUBLISHABLE_KEY") as? String,
           !key.isEmpty,
           !key.hasPrefix("$(") { // Not an unexpanded build variable
            return key
        }

        // Fallback: try environment-specific plist keys
        let envKey = "ORION_CLERK_PUBLISHABLE_KEY_\(OrionEnvironment.current.rawValue.uppercased())"
        if let key = Bundle.main.object(forInfoDictionaryKey: envKey) as? String,
           !key.isEmpty {
            return key
        }

        #if DEBUG
        // In debug, return a placeholder that will cause a clear error
        assertionFailure("""
            Missing ORION_CLERK_PUBLISHABLE_KEY in Info.plist.

            Add this to your Info.plist:
            <key>ORION_CLERK_PUBLISHABLE_KEY</key>
            <string>$(ORION_CLERK_PUBLISHABLE_KEY)</string>

            Then configure ORION_CLERK_PUBLISHABLE_KEY in your .xcconfig or build settings.
            """)
        return "pk_test_MISSING_KEY"
        #else
        fatalError("Missing ORION_CLERK_PUBLISHABLE_KEY in Info.plist")
        #endif
    }

    /// The Clerk frontend API URL for the current environment.
    /// Optional - only needed if using custom Clerk domain.
    public static var frontendAPIURL: String? {
        Bundle.main.object(forInfoDictionaryKey: "ORION_CLERK_FRONTEND_API") as? String
    }

    /// The Clerk issuer URL used for JWT validation.
    /// This should match the issuer in your Clerk dashboard.
    public static var issuerURL: String? {
        Bundle.main.object(forInfoDictionaryKey: "ORION_CLERK_ISSUER") as? String
    }

    // MARK: - Environment Info

    /// Current Orion environment
    public static var environment: OrionEnvironment {
        OrionEnvironment.current
    }

    /// Human-readable environment name
    public static var environmentName: String {
        switch environment {
        case .development:
            return "Development"
        case .staging:
            return "Staging"
        case .production:
            return "Production"
        }
    }

    /// Whether this is a development build
    public static var isDevelopment: Bool {
        environment == .development
    }

    /// Whether this is a production build
    public static var isProduction: Bool {
        environment == .production
    }

    // MARK: - Validation

    /// Validate that the Clerk configuration is complete.
    /// Call this at app startup to catch configuration errors early.
    public static func validate() throws {
        let key = publishableKey

        guard !key.isEmpty else {
            throw OrionClerkConfigError.missingPublishableKey
        }

        guard key.hasPrefix("pk_test_") || key.hasPrefix("pk_live_") else {
            throw OrionClerkConfigError.invalidPublishableKey(key)
        }

        // Warn if using test key in production
        if isProduction && key.hasPrefix("pk_test_") {
            assertionFailure("Using test Clerk key in production build!")
        }

        // Warn if using live key in development
        if isDevelopment && key.hasPrefix("pk_live_") {
            print("Warning: Using live Clerk key in development build")
        }
    }
}

// MARK: - Configuration Errors

/// Errors related to Clerk configuration
public enum OrionClerkConfigError: Error, LocalizedError {
    case missingPublishableKey
    case invalidPublishableKey(String)
    case configurationMismatch(String)

    public var errorDescription: String? {
        switch self {
        case .missingPublishableKey:
            return "Clerk publishable key is not configured. Add ORION_CLERK_PUBLISHABLE_KEY to Info.plist."
        case .invalidPublishableKey(let key):
            return "Invalid Clerk publishable key format: \(key). Key must start with 'pk_test_' or 'pk_live_'."
        case .configurationMismatch(let message):
            return "Clerk configuration mismatch: \(message)"
        }
    }
}

// MARK: - App Identification

extension OrionClerkConfig {

    /// The current app's identifier within the Orion suite.
    /// Used to track which app originated a session or action.
    public static var sourceApp: String {
        guard let bundleId = Bundle.main.bundleIdentifier else {
            return "unknown"
        }

        // Extract app name from bundle ID (e.g., "com.orion.browser" -> "browser")
        let components = bundleId.split(separator: ".")
        if let last = components.last {
            return String(last)
        }

        return bundleId
    }

    /// Full list of Orion app bundle identifiers
    public static let orionAppBundleIds: Set<String> = [
        "com.orion.browser",
        "com.orion.communication",
        "com.orion.finance",
        "com.orion.calendar",
        "com.orion.email",
        "com.orion.tasks",
        "com.orion.dashboard",
        "com.orion.sleep",
        "com.orion.workouts",
        "com.orion.nutrition",
        "com.orion.dating",
        "com.orion.social"
    ]

    /// Check if running as an Orion app
    public static var isOrionApp: Bool {
        guard let bundleId = Bundle.main.bundleIdentifier else {
            return false
        }
        return orionAppBundleIds.contains(bundleId) || bundleId.hasPrefix("com.orion.")
    }
}
