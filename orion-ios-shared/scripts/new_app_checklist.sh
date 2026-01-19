#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <app-name>"
  echo ""
  echo "Example: $0 fitness"
  echo "         $0 social"
  exit 1
fi

APP_NAME="${1,,}"  # lowercase
APP_NAME_CAPITALIZED="${APP_NAME^}"  # First letter capitalized

echo "========================================"
echo "  New Orion iOS App Onboarding Checklist"
echo "========================================"
echo ""
echo "App Name: $APP_NAME"
echo "Bundle ID: com.orion.$APP_NAME"
echo ""
echo "=========================================="
echo ""

cat << EOF
[ ] 1. CREATE XCODE PROJECT
    - Create new iOS project: "Orion${APP_NAME_CAPITALIZED}" or "${APP_NAME_CAPITALIZED}App"
    - Set Bundle Identifier: com.orion.$APP_NAME
    - Set Team: Orion Development Team
    - Set Deployment Target: iOS 15.0+

[ ] 2. CONFIGURE KEYCHAIN SHARING
    File: ${APP_NAME_CAPITALIZED}.entitlements (or project entitlements)

    Add to entitlements:
    <key>keychain-access-groups</key>
    <array>
        <string>\$(AppIdentifierPrefix)com.orion.shared</string>
    </array>

    Enable in Xcode:
    - Target > Signing & Capabilities > + Capability > Keychain Sharing
    - Add group: com.orion.shared

[ ] 3. CONFIGURE INFO.PLIST
    Add the following keys to Info.plist:

    <key>ORION_CLERK_PUBLISHABLE_KEY</key>
    <string>\$(ORION_CLERK_PUBLISHABLE_KEY)</string>

    <key>ORION_API_BASE_URL</key>
    <string>\$(ORION_API_BASE_URL)</string>

    <key>ORION_ENVIRONMENT</key>
    <string>\$(ORION_ENVIRONMENT)</string>

[ ] 4. CREATE XCCONFIG FILES
    Create Config/Debug.xcconfig:
    ORION_CLERK_PUBLISHABLE_KEY = pk_test_xxxx
    ORION_API_BASE_URL = https://api.dev.orion.com
    ORION_ENVIRONMENT = development

    Create Config/Release.xcconfig:
    ORION_CLERK_PUBLISHABLE_KEY = pk_live_xxxx
    ORION_API_BASE_URL = https://api.orion.com
    ORION_ENVIRONMENT = production

[ ] 5. SYNC SHARED CODE
    Run from orion-ios-shared directory:
    ./scripts/sync_to_ios_repos.sh

    This will create: OrionShared/ in your project

[ ] 6. ADD ORIONSHARED TO XCODE PROJECT
    - Drag OrionShared/ folder into Xcode project
    - Select "Create folder references"
    - Ensure target membership is checked

[ ] 7. IMPORT AND INITIALIZE
    In AppDelegate.swift or App.swift:

    import OrionShared

    // In didFinishLaunchingWithOptions or init:
    OrionShared.configure()

[ ] 8. VERIFY AUTHENTICATION FLOW
    Test the following:
    - Sign up with new account
    - Sign in with existing account
    - Token refresh
    - Sign out
    - Keychain token persistence

[ ] 9. ADD TO TEST HARNESS
    Update orion-ios-shared/Tests/IntegrationTests.swift:
    - Add test case for $APP_NAME authentication
    - Add test case for $APP_NAME API calls

[ ] 10. UPDATE CI/CD
    - Add ios-$APP_NAME to GitHub Actions workflow
    - Configure build secrets for $APP_NAME
    - Set up TestFlight deployment

[ ] 11. DOCUMENTATION
    - Update README.md in ios-$APP_NAME
    - Add app-specific API documentation
    - Document any custom configurations

========================================

QUICK VERIFICATION:
Run: ./scripts/verify_ios_repos.sh

This will check:
- Keychain access group configuration
- ORION_CLERK_PUBLISHABLE_KEY in Info.plist
- OrionShared directory exists

========================================

SUPPORT:
- Documentation: docs/NEW_APP_ONBOARDING.md
- Issues: Contact iOS Platform Team
- Slack: #orion-ios-platform

EOF
