import WatchKit

enum Haptics {
    static func press() {
        WKInterfaceDevice.current().play(.start)
    }

    static func release() {
        WKInterfaceDevice.current().play(.stop)
    }

    static func incoming() {
        WKInterfaceDevice.current().play(.notification)
    }

    static func invite() {
        WKInterfaceDevice.current().play(.directionUp)
    }

    static func success() {
        WKInterfaceDevice.current().play(.success)
    }

    static func click() {
        WKInterfaceDevice.current().play(.click)
    }

    static func detent() {
        WKInterfaceDevice.current().play(.click)
    }

    static func failure() {
        WKInterfaceDevice.current().play(.failure)
    }
}
