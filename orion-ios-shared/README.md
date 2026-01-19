# Orion iOS Shared

The single source of truth for shared iOS code across all Orion apps.

## Overview

This package contains shared code, components, and configurations used by all Orion iOS applications. By centralizing shared code here, we ensure consistency across apps and reduce code duplication.

## Structure

```
orion-ios-shared/
├── Shared/
│   ├── AuthKit/          # Authentication and session management
│   │   ├── OrionAuthKit.swift      # Unified auth manager
│   │   ├── OrionClerkConfig.swift  # Clerk configuration
│   │   └── OrionKeychain.swift     # Secure keychain wrapper
│   ├── EventTypes/       # Shared event type definitions
│   │   └── EventTypes.swift        # Common event types
│   ├── UI/               # Shared UI components
│   │   └── OrionBanner.swift       # Reusable banner component
│   └── Constants.swift   # Shared constants
└── README.md
```

## Components

### AuthKit

The AuthKit module provides unified authentication across all Orion apps:

- **OrionAuthKit**: Main authentication manager with silent sign-in, session management, and app lock support
- **OrionClerkConfig**: Clerk SDK configuration for all environments (dev/staging/prod)
- **OrionKeychain**: Secure keychain wrapper for credential sharing across apps

#### Usage

```swift
import SharedKit

@main
struct MyApp: App {
    @StateObject private var auth = OrionAuthKit.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .task { await auth.bootstrap() }
                .environmentObject(auth)
        }
    }
}
```

### EventTypes

Defines common event types used across all Orion apps. These are auto-generated from suite-contracts and should not be edited manually.

```swift
let eventType = OrionEventType.browserPageVisited
print(eventType.sourceApp) // "browser"
```

### UI Components

Shared UI components for consistent look and feel:

- **OrionBanner**: A reusable banner component for displaying messages

```swift
OrionBanner(
    title: "Success",
    message: "Operation completed",
    style: .success,
    dismissAction: { }
)

// Or use as a toast
ContentView()
    .orionToast(
        isPresented: $showToast,
        title: "Saved",
        style: .success
    )
```

### Constants

Shared constants including:

- Keychain access group identifier
- App group identifier
- Bundle IDs for all Orion apps

## Integration

To use this shared code in an Orion app:

1. Add the package as a local dependency in your Xcode project
2. Import the necessary modules in your Swift files
3. Configure your app's entitlements to include the shared keychain group

### Entitlements

Ensure your app includes these entitlements:

```xml
<key>keychain-access-groups</key>
<array>
    <string>$(AppIdentifierPrefix)com.orion.shared</string>
</array>
<key>com.apple.security.application-groups</key>
<array>
    <string>group.com.orion.shared</string>
</array>
```

## Development

When making changes to shared code:

1. Ensure changes are backward compatible
2. Update all consuming apps if breaking changes are necessary
3. Keep EventTypes.swift in sync with suite-contracts
4. Test changes across multiple apps before merging

## Source

This code is derived from:
- `ios-sharedkit` - Original shared kit implementation
- `suite-contracts` - Event type definitions
