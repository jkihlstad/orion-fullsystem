// OrionBanner.swift
// Shared UI component for displaying banners across Orion apps

import SwiftUI

// MARK: - Banner Style

/// Style configuration for OrionBanner
public enum OrionBannerStyle {
    case info
    case success
    case warning
    case error

    var backgroundColor: Color {
        switch self {
        case .info:
            return Color.blue.opacity(0.1)
        case .success:
            return Color.green.opacity(0.1)
        case .warning:
            return Color.orange.opacity(0.1)
        case .error:
            return Color.red.opacity(0.1)
        }
    }

    var foregroundColor: Color {
        switch self {
        case .info:
            return .blue
        case .success:
            return .green
        case .warning:
            return .orange
        case .error:
            return .red
        }
    }

    var iconName: String {
        switch self {
        case .info:
            return "info.circle.fill"
        case .success:
            return "checkmark.circle.fill"
        case .warning:
            return "exclamationmark.triangle.fill"
        case .error:
            return "xmark.circle.fill"
        }
    }
}

// MARK: - Banner View

/// A reusable banner component for displaying messages across Orion apps
public struct OrionBanner: View {
    let title: String
    let message: String?
    let style: OrionBannerStyle
    let dismissAction: (() -> Void)?

    public init(
        title: String,
        message: String? = nil,
        style: OrionBannerStyle = .info,
        dismissAction: (() -> Void)? = nil
    ) {
        self.title = title
        self.message = message
        self.style = style
        self.dismissAction = dismissAction
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: style.iconName)
                .font(.title3)
                .foregroundColor(style.foregroundColor)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundColor(.primary)

                if let message = message {
                    Text(message)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            if let dismissAction = dismissAction {
                Button(action: dismissAction) {
                    Image(systemName: "xmark")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding()
        .background(style.backgroundColor)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(style.foregroundColor.opacity(0.3), lineWidth: 1)
        )
    }
}

// MARK: - Toast Modifier

/// A view modifier for displaying toast-style banners
public struct OrionToastModifier: ViewModifier {
    @Binding var isPresented: Bool
    let title: String
    let message: String?
    let style: OrionBannerStyle
    let duration: TimeInterval

    public func body(content: Content) -> some View {
        ZStack {
            content

            if isPresented {
                VStack {
                    OrionBanner(
                        title: title,
                        message: message,
                        style: style,
                        dismissAction: { isPresented = false }
                    )
                    .padding(.horizontal)
                    .transition(.move(edge: .top).combined(with: .opacity))

                    Spacer()
                }
                .animation(.spring(), value: isPresented)
                .onAppear {
                    if duration > 0 {
                        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
                            isPresented = false
                        }
                    }
                }
            }
        }
    }
}

// MARK: - View Extension

extension View {
    /// Display a toast-style banner
    /// - Parameters:
    ///   - isPresented: Binding to control banner visibility
    ///   - title: The banner title
    ///   - message: Optional message text
    ///   - style: The banner style
    ///   - duration: Auto-dismiss duration (0 for no auto-dismiss)
    public func orionToast(
        isPresented: Binding<Bool>,
        title: String,
        message: String? = nil,
        style: OrionBannerStyle = .info,
        duration: TimeInterval = 3.0
    ) -> some View {
        modifier(OrionToastModifier(
            isPresented: isPresented,
            title: title,
            message: message,
            style: style,
            duration: duration
        ))
    }
}

// MARK: - Preview

#if DEBUG
struct OrionBanner_Previews: PreviewProvider {
    static var previews: some View {
        VStack(spacing: 16) {
            OrionBanner(
                title: "Information",
                message: "This is an informational message.",
                style: .info,
                dismissAction: {}
            )

            OrionBanner(
                title: "Success",
                message: "Operation completed successfully.",
                style: .success,
                dismissAction: {}
            )

            OrionBanner(
                title: "Warning",
                message: "Please review before continuing.",
                style: .warning,
                dismissAction: {}
            )

            OrionBanner(
                title: "Error",
                message: "Something went wrong.",
                style: .error,
                dismissAction: {}
            )
        }
        .padding()
        .previewLayout(.sizeThatFits)
    }
}
#endif
