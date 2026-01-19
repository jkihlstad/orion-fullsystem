#!/usr/bin/env bash
#
# Orion iOS App Generator
#
# Creates a new iOS app repo with all required OrionSuiteKit integration.
# Windows 126-127: Complete OrionAppRuntime setup with all required patterns.
#
# Usage:
#   ./tools/new_ios_app.sh <repo-name> <AppName> <bundle-id> <app-id>
#   ./tools/new_ios_app.sh ios-habits OrionHabits com.orion.habits habits
#
set -euo pipefail

REPO_NAME="${1:?Usage: $0 <repo-name> <AppName> <bundle-id> <app-id>}"
APP_NAME="${2:?Missing AppName}"
BUNDLE_ID="${3:?Missing bundle-id}"
APP_ID="${4:?Missing app-id}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(dirname "$SCRIPT_DIR")"
TARGET="$ROOT/repos/$REPO_NAME"

if [[ -e "$TARGET" ]]; then
    echo "[ERROR] Already exists: $TARGET"
    exit 1
fi

echo "Creating $REPO_NAME..."

# Create directory structure
mkdir -p "$TARGET/ios/$APP_NAME/App/Navigation"
mkdir -p "$TARGET/ios/$APP_NAME/App/Theme"
mkdir -p "$TARGET/ios/$APP_NAME/App/Questionnaire"
mkdir -p "$TARGET/ios/$APP_NAME/App/Settings"
mkdir -p "$TARGET/ios/$APP_NAME/App/DeepLinks"
mkdir -p "$TARGET/ios/$APP_NAME/App/Features"
mkdir -p "$TARGET/ios/$APP_NAME/App/Config"

# App Config
cat > "$TARGET/ios/$APP_NAME/App/Config/AppConfig.swift" << 'SWIFT_EOF'
import Foundation

enum AppConfig {
    /// Gateway base URL for backend communication
    static let gatewayBaseURL = URL(string: "https://gateway.orion.app")!

    /// App identifier for backend routing
    static let appId: OrionAppId = .APP_ID

    /// Current consent version (update when privacy policy changes)
    static let consentVersion = "2026-01-11"
}
SWIFT_EOF

sed -i '' "s/APP_ID/$APP_ID/g" "$TARGET/ios/$APP_NAME/App/Config/AppConfig.swift"

# Main App Entry (Windows 126-127 compliant)
cat > "$TARGET/ios/$APP_NAME/App/${APP_NAME}App.swift" << 'SWIFT_EOF'
import SwiftUI
import OrionSuiteKit

@main
struct APP_NAMEApp: App {
    @StateObject private var runtime = OrionAppRuntime(
        backend: OrionBackend(
            baseURL: AppConfig.gatewayBaseURL,
            appId: .APP_ID
        ),
        getJWT: { try await ClerkTokenProvider.shared.getToken() }
    )

    var body: some Scene {
        WindowGroup {
            OrionAppShell(appId: .APP_ID) {
                OrionNavigationScaffold(
                    title: "APP_NAME",
                    settingsDestination: { SettingsView() }
                ) {
                    ContentView()
                }
            }
            .environmentObject(runtime)
            .onOpenURL { url in
                if let action = OrionDeepLinkRouter.parse(url) {
                    runtime.smoke.handle(action)
                }
            }
        }
    }
}
SWIFT_EOF

# Replace placeholders
sed -i '' "s/APP_NAME/$APP_NAME/g" "$TARGET/ios/$APP_NAME/App/${APP_NAME}App.swift"
sed -i '' "s/APP_ID/$APP_ID/g" "$TARGET/ios/$APP_NAME/App/${APP_NAME}App.swift"

# ContentView
cat > "$TARGET/ios/$APP_NAME/App/Features/ContentView.swift" << 'SWIFT_EOF'
import SwiftUI
import OrionSuiteKit

struct ContentView: View {
    @EnvironmentObject private var runtime: OrionAppRuntime

    var body: some View {
        ScrollView {
            VStack(spacing: OrionTheme.Spacing.md) {
                GlassCard {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Welcome to APP_NAME")
                            .font(.title2.bold())
                            .foregroundStyle(.white)
                        Text("Start building your features here.")
                            .foregroundStyle(.white.opacity(0.7))
                    }
                }

                // Questionnaire integration for avatar profile
                OrionQuestionnaireHostView(
                    moduleId: "avatar_profile",
                    onComplete: { responses in
                        runtime.events.emitEvent(.questionnaireCompleted(
                            moduleId: "avatar_profile",
                            responses: responses
                        ))
                    }
                )
            }
            .padding(OrionTheme.Spacing.md)
        }
        .navigationTitle("Home")
    }
}

#Preview {
    ContentView()
        .environmentObject(OrionAppRuntime.preview)
}
SWIFT_EOF

sed -i '' "s/APP_NAME/$APP_NAME/g" "$TARGET/ios/$APP_NAME/App/Features/ContentView.swift"

# Settings View
cat > "$TARGET/ios/$APP_NAME/App/Settings/SettingsView.swift" << 'SWIFT_EOF'
import SwiftUI
import OrionSuiteKit

struct SettingsView: View {
    @EnvironmentObject private var runtime: OrionAppRuntime

    var body: some View {
        List {
            Section("Preferences") {
                NavigationLink {
                    OrionPersonalizationSettingsView()
                } label: {
                    Label("Personalization", systemImage: "paintbrush")
                }

                NavigationLink {
                    OrionQuestionnaireView(moduleId: "APP_ID_preferences")
                } label: {
                    Label("Preferences Questionnaire", systemImage: "list.bullet.clipboard")
                }
            }

            Section("Account") {
                NavigationLink {
                    AccountSettingsView()
                } label: {
                    Label("Account", systemImage: "person.circle")
                }
            }

            Section("About") {
                NavigationLink {
                    AboutView()
                } label: {
                    Label("About APP_NAME", systemImage: "info.circle")
                }
            }
        }
        .navigationTitle("Settings")
    }
}

struct AccountSettingsView: View {
    var body: some View {
        Text("Account Settings")
            .navigationTitle("Account")
    }
}

struct AboutView: View {
    var body: some View {
        Text("APP_NAME v1.0")
            .navigationTitle("About")
    }
}

#Preview {
    NavigationStack {
        SettingsView()
            .environmentObject(OrionAppRuntime.preview)
    }
}
SWIFT_EOF

sed -i '' "s/APP_NAME/$APP_NAME/g" "$TARGET/ios/$APP_NAME/App/Settings/SettingsView.swift"
sed -i '' "s/APP_ID/$APP_ID/g" "$TARGET/ios/$APP_NAME/App/Settings/SettingsView.swift"

# DeepLinks
cat > "$TARGET/ios/$APP_NAME/App/DeepLinks/SmokeDeepLinks.swift" << 'SWIFT_EOF'
import Foundation
import OrionSuiteKit

// Deep link handling is done via OrionSuiteKit's OrionDeepLinkRouter.
// The main App struct handles .onOpenURL and routes to runtime.smoke.handle()
//
// Supported deep link formats:
//   orion://APP_ID/feature/action?param=value
//   https://orion.app/APP_ID/feature/action?param=value
//
// Add app-specific feature handlers here if needed.

enum AppSmokeFeatures {
    /// Register custom smoke test handlers with the runtime
    static func register(with runner: OrionSmokeRunner) {
        runner.register("custom_action") { params in
            // Handle custom action
            print("Custom action triggered with params: \(params)")
        }

        runner.register("navigate_to") { params in
            guard let destination = params["destination"] else { return }
            // Handle navigation
            print("Navigate to: \(destination)")
        }
    }
}
SWIFT_EOF

sed -i '' "s/APP_ID/$APP_ID/g" "$TARGET/ios/$APP_NAME/App/DeepLinks/SmokeDeepLinks.swift"

# Questionnaire integration
cat > "$TARGET/ios/$APP_NAME/App/Questionnaire/QuestionnaireIntegration.swift" << 'SWIFT_EOF'
import SwiftUI
import OrionSuiteKit

/// Avatar profile questionnaire for user onboarding
struct AvatarProfileQuestionnaire: View {
    @EnvironmentObject private var runtime: OrionAppRuntime
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        OrionQuestionnaireHostView(
            moduleId: "avatar_profile",
            onComplete: { responses in
                runtime.events.emitEvent(.questionnaireCompleted(
                    moduleId: "avatar_profile",
                    responses: responses
                ))
                dismiss()
            }
        )
    }
}

/// Preferences questionnaire for app customization
struct PreferencesQuestionnaire: View {
    @EnvironmentObject private var runtime: OrionAppRuntime
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        OrionQuestionnaireHostView(
            moduleId: "APP_ID_preferences",
            onComplete: { responses in
                runtime.events.emitEvent(.questionnaireCompleted(
                    moduleId: "APP_ID_preferences",
                    responses: responses
                ))
                dismiss()
            }
        )
    }
}

#Preview("Avatar Profile") {
    AvatarProfileQuestionnaire()
        .environmentObject(OrionAppRuntime.preview)
}
SWIFT_EOF

sed -i '' "s/APP_ID/$APP_ID/g" "$TARGET/ios/$APP_NAME/App/Questionnaire/QuestionnaireIntegration.swift"

# README
cat > "$TARGET/README.md" << EOF
# $REPO_NAME

**Bundle ID:** $BUNDLE_ID
**App ID:** $APP_ID

## Requirements

This app uses OrionSuiteKit and includes all required patterns (Windows 126-127):

- OrionAppShell as root container
- OrionNavigationScaffold for navigation with settings destination
- OrionAppRuntime setup with backend and JWT provider
- .environmentObject(runtime) injection
- .onOpenURL handler with OrionDeepLinkRouter
- Settings screen with OrionPersonalizationSettingsView link
- OrionQuestionnaireHostView integration for avatar_profile
- OrionBackend and OrionEventEmitter for backend communication

## Setup

1. Add OrionSuiteKit as Swift Package dependency
2. Configure ClerkTokenProvider with your Clerk publishable key
3. Update AppConfig.swift with your gateway URL
4. Create questionnaire modules:
   - avatar_profile.json
   - ${APP_ID}_preferences.json

## Directory Structure

\`\`\`
ios/$APP_NAME/App/
  Config/           # App configuration
  DeepLinks/        # Deep link handling (smoke tests)
  Features/         # Feature views
  Navigation/       # Navigation components
  Questionnaire/    # Questionnaire integration
  Settings/         # Settings views
  Theme/            # Theme customization
\`\`\`

## Suite Compliance

This app must pass:
- \`guard_ios_suite_style.py\`
- \`guard_backend_integration.py\`

Run guards to verify:
\`\`\`bash
python3 tools/guards/guard_ios_suite_style.py
python3 tools/guards/guard_backend_integration.py
\`\`\`
EOF

# Package.swift for SPM dependencies reference
cat > "$TARGET/Package.swift.reference" << 'EOF'
// Add to your Xcode project as Swift Package dependency:
// https://github.com/your-org/ios-suite-kit.git
//
// Or add as local package:
// .package(path: "../ios-suite-kit")
//
// Required dependencies:
// - OrionSuiteKit (provides OrionAppShell, OrionNavigationScaffold, etc.)
// - ClerkAuth (provides ClerkTokenProvider)
EOF

echo ""
echo "[SUCCESS] Created $REPO_NAME at $TARGET"
echo ""
echo "Next steps:"
echo "  1. Open in Xcode and create iOS App target"
echo "  2. Add OrionSuiteKit as Swift Package dependency"
echo "  3. Configure ClerkTokenProvider in your app"
echo "  4. Update AppConfig.swift with your gateway URL"
echo "  5. Create questionnaire modules:"
echo "     - avatar_profile.json"
echo "     - ${APP_ID}_preferences.json"
echo "  6. Run guards to verify compliance:"
echo "     python3 tools/guards/guard_ios_suite_style.py"
echo "     python3 tools/guards/guard_backend_integration.py"
echo ""
echo "Generated app includes (Windows 126-127):"
echo "  - OrionAppRuntime with OrionBackend and ClerkTokenProvider"
echo "  - .environmentObject(runtime) injection"
echo "  - .onOpenURL with OrionDeepLinkRouter"
echo "  - SettingsView with OrionPersonalizationSettingsView"
echo "  - OrionQuestionnaireHostView for avatar_profile"
