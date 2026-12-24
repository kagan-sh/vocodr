import AppKit
import SwiftUI

enum Haptics {
    @MainActor static var perform: (NSHapticFeedbackManager.FeedbackPattern) -> Void = {
        NSHapticFeedbackManager.defaultPerformer.perform($0, performanceTime: .now)
    }
}

enum Announcement {
    @MainActor static var post: (String) -> Void = {
        AccessibilityNotification.Announcement($0).post()
    }
}
