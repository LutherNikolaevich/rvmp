import AppKit
import RvmpCore
import SwiftUI
import UserNotifications

struct BannerItem: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let message: String
}

@MainActor
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    private var bannerPanel: NSPanel?
    private var dismissTask: Task<Void, Never>?
    private var activeBannerItems: [BannerItem] = []
    private var lastBannerSoundAt: Date?

    private var supportsUserNotifications: Bool {
        Bundle.main.bundleIdentifier != nil && Bundle.main.bundleURL.pathExtension == "app"
    }

    func configure() {
        guard supportsUserNotifications else { return }
        UNUserNotificationCenter.current().delegate = self
    }

    func requestAuthorizationIfNeeded() {
        guard supportsUserNotifications else { return }
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: "didRequestNotifications") else { return }
        Task {
            let granted = try? await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound])
            if granted != nil {
                defaults.set(true, forKey: "didRequestNotifications")
            }
        }
    }

    func notify(title: String, body: String, sound: Bool) {
        guard supportsUserNotifications else {
            showBanner(title: title, body: body, sound: sound)
            return
        }
        Task {
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                let content = UNMutableNotificationContent()
                content.title = title
                content.body = body
                if sound {
                    content.sound = .default
                }
                let request = UNNotificationRequest(
                    identifier: UUID().uuidString,
                    content: content,
                    trigger: nil
                )
                do {
                    try await center.add(request)
                } catch {
                    showBanner(title: title, body: body, sound: sound)
                }
            default:
                showBanner(title: title, body: body, sound: sound)
            }
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    private func showBanner(title: String, body: String, sound: Bool) {
        if !activeBannerItems.contains(where: { $0.title == title && $0.message == body }) {
            activeBannerItems.append(BannerItem(title: title, message: body))
        }

        if sound {
            let now = Date()
            if lastBannerSoundAt.map({ now.timeIntervalSince($0) >= 1.0 }) ?? true {
                NSSound.beep()
                lastBannerSoundAt = now
            }
        }

        let hosting = NSHostingView(
            rootView: NotificationBannerView(items: activeBannerItems)
        )
        let size = hosting.fittingSize
        let panelRect = NSRect(x: 0, y: 0, width: 340, height: max(96, size.height))

        if let panel = bannerPanel {
            panel.contentView = hosting
            panel.setContentSize(panelRect.size)
            positionBanner(panel)
            panel.orderFrontRegardless()
        } else {
            let panel = NSPanel(
                contentRect: panelRect,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.level = .floating
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.isReleasedWhenClosed = false
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.contentView = hosting
            panel.alphaValue = 0
            positionBanner(panel)
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.2
                panel.animator().alphaValue = 1
            }
            bannerPanel = panel
        }

        dismissTask?.cancel()
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            self?.closeBanner()
        }
    }

    private func positionBanner(_ panel: NSPanel) {
        if let screen = NSScreen.active {
            let frame = screen.visibleFrame
            panel.setFrameOrigin(
                NSPoint(x: frame.maxX - panel.frame.width - 16, y: frame.maxY - panel.frame.height - 16)
            )
        }
    }

    private func closeBanner() {
        dismissTask?.cancel()
        dismissTask = nil
        activeBannerItems = []
        guard let panel = bannerPanel else { return }
        bannerPanel = nil
        panel.contentView = nil
        panel.orderOut(nil)
        panel.close()
    }
}

struct NotificationBannerView: View {
    let items: [BannerItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index > 0 {
                    Divider()
                }
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: AppSymbol.notification)
                        .font(.title3)
                        .foregroundStyle(.tint)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.title)
                            .font(.headline)
                        Text(item.message)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(14)
        .frame(width: 324, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(0.12))
        }
        .padding(8)
    }
}

extension NSScreen {
    static var active: NSScreen? {
        let location = NSEvent.mouseLocation
        return screens.first { $0.frame.contains(location) } ?? main
    }
}
