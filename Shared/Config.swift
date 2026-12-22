import Foundation

enum AppConfig {
    static let displayName = "Quick Walkie Talkie"
    static let bundleID = "com.rushilchopra.quickwalkietalkie"
    static let developmentTeam = "SG4YJW2K5Z"
    static let appStoreConnectAppleID = "6849696694"
    static let appStoreURL = "https://apps.apple.com/app/id6849696694"

    /// iOS OAuth client ID from Google Cloud for com.rushilchopra.quickwalkietalkie.
    static var googleIOSClientID: String {
        let configured = Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String ?? ""
        return configured.isEmpty
            ? "351541500675-grqj6mpg2r25f3f4a0st7pmfe4rbm96o.apps.googleusercontent.com"
            : configured
    }

    static var googleReversedClientID: String {
        if let scheme = Bundle.main.object(forInfoDictionaryKey: "GIDReversedClientID") as? String, !scheme.isEmpty {
            return scheme
        }
        let clientID = googleIOSClientID
        guard clientID.hasSuffix(".apps.googleusercontent.com") else { return "" }
        let prefix = clientID.replacingOccurrences(of: ".apps.googleusercontent.com", with: "")
        return "com.googleusercontent.apps.\(prefix)"
    }

    /// Change this to your deployed HTTPS Render URL before App Store submission.
    static let productionAPIBaseURL = "https://quick-walkie-talkie.onrender.com"

    static var apiBaseURL: URL {
        if let override = ProcessInfo.processInfo.environment["QWT_API_BASE_URL"],
           let url = URL(string: override) {
            return url
        }
        #if targetEnvironment(simulator)
        return URL(string: "http://127.0.0.1:8787")!
        #else
        return URL(string: productionAPIBaseURL)!
        #endif
    }

    static var websocketURL: URL {
        var components = URLComponents(url: apiBaseURL, resolvingAgainstBaseURL: false)!
        components.scheme = (apiBaseURL.scheme == "https") ? "wss" : "ws"
        components.path = "/ws"
        return components.url!
    }
}
