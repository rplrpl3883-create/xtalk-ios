import Foundation
import UIKit
import UserNotifications

/// Push registration (`POST /notifications/push-token`, contract §4.12).
///
/// IMPORTANT — server limitation (contract §8.3): the server sends push via
/// Firebase Cloud Messaging and its message currently sets only an `android`
/// block — there is NO `apns` payload. APNs delivery / priority / sound /
/// badge will therefore use FCM defaults unless the server adds an `apns`
/// block. Flag this to the backend owner before relying on iOS push for
/// calls. The iOS client must obtain an FCM token (Firebase iOS SDK) and
/// register it here; this service registers the APNs device token the same
/// way so the plumbing is ready either way.
public final class PushService {

    public static let shared = PushService()

    private init() {}

    public func requestAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .badge, .sound])
        } catch {
            return false
        }
    }

    public func registerForRemoteNotifications() {
        // Must be called on the main thread.
        Task { @MainActor in
            UIApplication.shared.registerForRemoteNotifications()
        }
    }

    /// Registers a device token with the server. Pass the raw APNs device
    /// token (or the FCM token bytes); it is sent as a lowercase hex string.
    public func registerToken(_ deviceToken: Data) async throws {
        let hexString = deviceToken.map { String(format: "%02.2hhx", $0) }.joined()
        try await APIClient.shared.requestVoid(
            .post, "notifications/push-token", body: ["token": hexString])
    }
}
