# Window 11 — SharedKit Swift Package Guide

## Why SharedKit?

Instead of copy/pasting shared code across 12 iOS apps:
- One Swift Package used by all apps
- Single source of truth for contracts, networking, outbox
- Easy updates across the ecosystem

## Structure

```
ios-sharedkit/
├── Package.swift
├── Sources/SharedKit/
│   ├── SharedKit.swift          # Module entry
│   ├── AppContainer.swift       # DI container
│   ├── Contracts/
│   │   ├── EventEnvelope.swift
│   │   ├── AnyCodable.swift
│   │   └── RegistryLoader.swift
│   ├── Networking/
│   │   └── GatewayClient.swift
│   ├── Outbox/
│   │   ├── OutboxStore.swift
│   │   └── OutboxUploader.swift
│   ├── UI/
│   │   └── ConsentCenterView.swift
│   └── Resources/
│       └── registry.json
└── Tests/SharedKitTests/
```

## Adding to Each App

### Xcode (Local)
1. Open your iOS project
2. File → Add Package Dependencies
3. Click "Add Local..."
4. Select `~/ecosystem/repos/ios-sharedkit`

### Package.swift (SPM)
```swift
dependencies: [
    .package(path: "../ios-sharedkit")
],
targets: [
    .target(name: "YourApp", dependencies: ["SharedKit"])
]
```

## AppContainer Pattern

Each app creates ONE container at startup:

```swift
@main
struct MyApp: App {
    @StateObject private var container = AppContainer(
        sourceApp: "my-app-name",
        gatewayBaseURL: URL(string: "https://gateway.example.com")!,
        getJWT: { try await YourAuthProvider.getToken() }
    )

    var body: some Scene {
        WindowGroup {
            RootView()
                .appContainer(container)
                .task { container.startUploader() }
        }
    }
}
```

## Quick Reference

| Task | Code |
|------|------|
| Queue event | `container.queueEvent(eventType: "...", payload: [...])` |
| Get policy | `RegistryLoader.shared.getPolicy(for: "event.type")` |
| Show consents | `ConsentCenterView(gateway: container.gateway)` |
| Manual upload | `await container.uploader.flush()` |
