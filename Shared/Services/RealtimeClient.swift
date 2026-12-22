import Foundation

@MainActor
final class RealtimeClient: ObservableObject {
    var onEvent: (([String: Any]) -> Void)?
    var onConnectionChange: ((Bool) -> Void)?

    private var task: URLSessionWebSocketTask?
    private var pingTimer: Timer?
    private var token: String?

    func connect(token: String) {
        disconnect()
        self.token = token
        var components = URLComponents(url: AppConfig.websocketURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "token", value: token)]
        guard let url = components.url else { return }
        let task = URLSession.shared.webSocketTask(with: url)
        self.task = task
        task.resume()
        listen()
        pingTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.send(["type": "ping"])
            }
        }
    }

    func disconnect() {
        pingTimer?.invalidate()
        pingTimer = nil
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        onConnectionChange?(false)
    }

    func send(_ payload: [String: Any]) {
        guard let task, let data = try? JSONSerialization.data(withJSONObject: payload),
              let text = String(data: data, encoding: .utf8) else { return }
        task.send(.string(text)) { _ in }
    }

    private func listen() {
        task?.receive { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                switch result {
                case .success(.string(let text)):
                    if let data = text.data(using: .utf8),
                       let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                        if (json["type"] as? String) == "welcome" {
                            self.onConnectionChange?(true)
                        }
                        self.onEvent?(json)
                    }
                    self.listen()
                case .success:
                    self.listen()
                case .failure:
                    self.onConnectionChange?(false)
                    self.reconnectSoon()
                }
            }
        }
    }

    private func reconnectSoon() {
        guard let token else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.connect(token: token)
        }
    }
}
