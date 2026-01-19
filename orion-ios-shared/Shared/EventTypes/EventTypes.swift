// EventTypes.swift
// Auto-generated from suite-contracts - DO NOT EDIT MANUALLY

import Foundation

public enum OrionEventType: String, Codable, CaseIterable, Sendable {
    // Browser
    case browserPageVisited = "browser.page_visited"
    case browserSearchPerformed = "browser.search_performed"
    case browserBookmarkAdded = "browser.bookmark_added"

    // Communication
    case commThreadCreated = "communication.thread_created"
    case commMessageSent = "communication.message_sent"
    case commCallStarted = "communication.call_started"

    // Finance
    case financeTransactionCreated = "finance.transaction_created"
    case financeAccountLinked = "finance.account_linked"

    // Calendar
    case calendarEventCreated = "calendar.event_created"
    case calendarEventUpdated = "calendar.event_updated"

    // Email
    case emailReceived = "email.received"
    case emailSent = "email.sent"

    // Tasks
    case taskCreated = "task.created"
    case taskCompleted = "task.completed"

    // Dashboard
    case dashboardViewed = "dashboard.viewed"

    public var sourceApp: String {
        rawValue.split(separator: ".").first.map(String.init) ?? "unknown"
    }
}
