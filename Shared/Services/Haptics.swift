#if os(watchOS)
import WatchKit
#elseif os(iOS)
import UIKit
#endif

enum Haptics {
    static func press() {
        guard AppSettings.hapticsEnabled else { return }
        #if os(watchOS)
        WKInterfaceDevice.current().play(.start)
        #elseif os(iOS)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        #endif
    }

    static func release() {
        guard AppSettings.hapticsEnabled else { return }
        #if os(watchOS)
        WKInterfaceDevice.current().play(.stop)
        #elseif os(iOS)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    static func incoming() {
        guard AppSettings.hapticsEnabled else { return }
        #if os(watchOS)
        WKInterfaceDevice.current().play(.notification)
        #elseif os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }

    static func invite() {
        guard AppSettings.hapticsEnabled else { return }
        #if os(watchOS)
        WKInterfaceDevice.current().play(.directionUp)
        #elseif os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        #endif
    }

    static func success() {
        guard AppSettings.hapticsEnabled else { return }
        #if os(watchOS)
        WKInterfaceDevice.current().play(.success)
        #elseif os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }

    static func click() {
        guard AppSettings.hapticsEnabled else { return }
        #if os(watchOS)
        WKInterfaceDevice.current().play(.click)
        #elseif os(iOS)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    static func detent() {
        click()
    }

    static func failure() {
        guard AppSettings.hapticsEnabled else { return }
        #if os(watchOS)
        WKInterfaceDevice.current().play(.failure)
        #elseif os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        #endif
    }
}
