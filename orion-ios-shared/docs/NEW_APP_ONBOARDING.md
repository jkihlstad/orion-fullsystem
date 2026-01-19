# Orion iOS New App Onboarding Guide

This guide provides step-by-step instructions for onboarding a new iOS app to the Orion platform, enabling shared authentication, keychain access, and common utilities.

## Prerequisites

- Xcode 14.0 or later
- Access to Orion Apple Developer account
- Clerk dashboard access for API keys
- Git access to orion-ios-shared repository

## Quick Start

For a quick checklist, run:
```bash
./scripts/new_app_checklist.sh <app-name>
```

## Step 1: Create Xcode Project

1. Create a new iOS project in Xcode
2. Use one of the following naming conventions:
   - `Orion<AppName>` (e.g., `OrionFitness`)
   - `<AppName>App` (e.g., `FitnessApp`)

3. Configure project settings:
   - **Bundle Identifier**: `com.orion.<appname>`
   - **Team**: Orion Development Team
   - **Deployment Target**: iOS 15.0 or later

### Example Bundle IDs
| App | Bundle ID |
|-----|-----------|
| Fitness | `com.orion.fitness` |
| Social | `com.orion.social` |
| Finance | `com.orion.finance` |

## Step 2: Configure Keychain Sharing

Keychain sharing allows all Orion apps to share authentication tokens, enabling single sign-on across the app ecosystem.

### Enable Capability

1. Select your target in Xcode
2. Go to **Signing & Capabilities**
3. Click **+ Capability**
4. Select **Keychain Sharing**
5. Add keychain group: `com.orion.shared`

### Entitlements File

Your `.entitlements` file should contain:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>keychain-access-groups</key>
    <array>
        <string>$(AppIdentifierPrefix)com.orion.shared</string>
    </array>
</dict>
</plist>
```

## Step 3: Configure Info.plist

Add the following keys to your `Info.plist`:

```xml
<key>ORION_CLERK_PUBLISHABLE_KEY</key>
<string>$(ORION_CLERK_PUBLISHABLE_KEY)</string>

<key>ORION_API_BASE_URL</key>
<string>$(ORION_API_BASE_URL)</string>

<key>ORION_ENVIRONMENT</key>
<string>$(ORION_ENVIRONMENT)</string>
```

### Required Keys

| Key | Description | Example |
|-----|-------------|---------|
| `ORION_CLERK_PUBLISHABLE_KEY` | Clerk authentication key | `pk_test_xxx` |
| `ORION_API_BASE_URL` | Backend API endpoint | `https://api.orion.com` |
| `ORION_ENVIRONMENT` | Environment identifier | `development`, `staging`, `production` |

## Step 4: Create Configuration Files

### Debug Configuration (Config/Debug.xcconfig)

```
// Debug Configuration
ORION_CLERK_PUBLISHABLE_KEY = pk_test_your_test_key_here
ORION_API_BASE_URL = https://api.dev.orion.com
ORION_ENVIRONMENT = development

// Build Settings
SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG
```

### Release Configuration (Config/Release.xcconfig)

```
// Release Configuration
ORION_CLERK_PUBLISHABLE_KEY = pk_live_your_live_key_here
ORION_API_BASE_URL = https://api.orion.com
ORION_ENVIRONMENT = production

// Build Settings
SWIFT_OPTIMIZATION_LEVEL = -O
```

### Link Configuration Files

1. In Xcode, select your project (not target)
2. Go to **Info** tab
3. Under **Configurations**, set:
   - Debug -> Debug.xcconfig
   - Release -> Release.xcconfig

## Step 5: Sync Shared Code

Run the sync script to copy shared code to your repository:

```bash
cd /path/to/orion-ios-shared
./scripts/sync_to_ios_repos.sh
```

This creates an `OrionShared/` directory in your project containing:
- Authentication managers
- Keychain utilities
- API clients
- Common UI components
- Shared models

## Step 6: Add OrionShared to Project

1. In Xcode, right-click on your project navigator
2. Select **Add Files to "<ProjectName>"**
3. Navigate to the `OrionShared/` folder
4. Select **Create folder references** (not groups)
5. Ensure your app target is checked
6. Click **Add**

### Verify Import

In any Swift file, verify the import works:

```swift
import OrionShared
```

## Step 7: Initialize OrionShared

### SwiftUI App

```swift
import SwiftUI
import OrionShared

@main
struct MyApp: App {
    init() {
        OrionShared.configure()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
```

### UIKit App

```swift
import UIKit
import OrionShared

@main
class AppDelegate: UIResponder, UIApplicationDelegate {

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        OrionShared.configure()
        return true
    }
}
```

## Step 8: Implement Authentication

### Basic Authentication Flow

```swift
import OrionShared

class AuthenticationManager {

    func signIn(email: String, password: String) async throws {
        try await OrionAuth.shared.signIn(email: email, password: password)
    }

    func signUp(email: String, password: String) async throws {
        try await OrionAuth.shared.signUp(email: email, password: password)
    }

    func signOut() async throws {
        try await OrionAuth.shared.signOut()
    }

    var isAuthenticated: Bool {
        OrionAuth.shared.isAuthenticated
    }
}
```

### Observing Authentication State

```swift
import SwiftUI
import OrionShared

struct ContentView: View {
    @StateObject private var auth = OrionAuth.shared

    var body: some View {
        Group {
            if auth.isAuthenticated {
                MainView()
            } else {
                LoginView()
            }
        }
    }
}
```

## Step 9: Verify Configuration

Run the verification script:

```bash
./scripts/verify_ios_repos.sh
```

This checks:
- [ ] Keychain access group in entitlements
- [ ] ORION_CLERK_PUBLISHABLE_KEY in Info.plist
- [ ] OrionShared directory exists

## Step 10: Add to Test Harness

Update the integration tests to include your app:

```swift
// Tests/IntegrationTests.swift

func testNewAppAuthentication() async throws {
    // Test authentication flow for new app
    let auth = OrionAuth.shared

    try await auth.signIn(
        email: "test@orion.com",
        password: "testpassword"
    )

    XCTAssertTrue(auth.isAuthenticated)

    try await auth.signOut()
    XCTAssertFalse(auth.isAuthenticated)
}
```

## Step 11: CI/CD Configuration

### GitHub Actions

Add your app to `.github/workflows/ios.yml`:

```yaml
jobs:
  build:
    strategy:
      matrix:
        app: [fitness, social, finance, your-new-app]

    steps:
      - uses: actions/checkout@v3

      - name: Build ${{ matrix.app }}
        run: |
          xcodebuild -project ios-${{ matrix.app }}/App.xcodeproj \
            -scheme App \
            -sdk iphonesimulator \
            -destination 'platform=iOS Simulator,name=iPhone 14'
```

### Required Secrets

Add these secrets to your repository:
- `ORION_CLERK_PUBLISHABLE_KEY_DEV`
- `ORION_CLERK_PUBLISHABLE_KEY_PROD`
- `APPLE_CERTIFICATE_BASE64`
- `APPLE_CERTIFICATE_PASSWORD`

## Troubleshooting

### Keychain Access Denied

**Symptom**: `errSecItemNotFound` or keychain access errors

**Solution**:
1. Verify entitlements file is included in target
2. Check keychain group matches exactly: `$(AppIdentifierPrefix)com.orion.shared`
3. Clean build folder and rebuild

### Clerk Key Not Found

**Symptom**: `ORION_CLERK_PUBLISHABLE_KEY is nil`

**Solution**:
1. Verify Info.plist contains the key
2. Check xcconfig file is linked to configuration
3. Ensure build configuration matches (Debug/Release)

### OrionShared Module Not Found

**Symptom**: `No such module 'OrionShared'`

**Solution**:
1. Re-run sync script: `./scripts/sync_to_ios_repos.sh`
2. Remove and re-add OrionShared folder reference
3. Clean build folder (Cmd+Shift+K)

### Token Not Shared Between Apps

**Symptom**: User must sign in separately in each app

**Solution**:
1. Verify all apps use same keychain group
2. Check apps are signed with same team
3. Ensure `$(AppIdentifierPrefix)` resolves to same value

## Support

- **Documentation**: This guide and inline code comments
- **Issues**: Open an issue in the orion-ios-shared repository
- **Slack**: #orion-ios-platform
- **Email**: ios-platform@orion.com

## Appendix: Project Structure

```
ios-<appname>/
├── <AppName>App/
│   ├── OrionShared/          # Synced shared code
│   │   ├── Auth/
│   │   ├── Keychain/
│   │   ├── API/
│   │   └── Models/
│   ├── Features/             # App-specific features
│   ├── Resources/
│   │   └── Info.plist
│   └── <AppName>.entitlements
├── Config/
│   ├── Debug.xcconfig
│   └── Release.xcconfig
├── Tests/
└── README.md
```

## Changelog

| Version | Date | Changes |
|---------|------|---------|
| 1.0 | 2024-01-15 | Initial onboarding guide |
| 1.1 | 2024-02-01 | Added troubleshooting section |
| 1.2 | 2024-03-01 | Updated for Clerk v2 |
