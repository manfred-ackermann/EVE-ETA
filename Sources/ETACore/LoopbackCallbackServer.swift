import Foundation
import Network

/// One-shot HTTP server on localhost that receives the EVE SSO redirect
/// (`http://localhost:51735/callback?code=…&state=…`) and shows a "you can close this tab" page.
/// Only accepts connections from this Mac.
public final class LoopbackCallbackServer: @unchecked Sendable {
    public static let defaultPort: UInt16 = 51735
    public static let callbackPath = "/callback"

    /// The port actually listened on (useful when started with `port: nil`).
    public private(set) var port: UInt16 = 0

    private let queue = DispatchQueue(label: "eve-eta.sso-callback")
    private var listener: NWListener?
    // Accessed only on `queue`.
    private var continuation: CheckedContinuation<URL, Error>?
    private var pendingResult: Result<URL, Error>?
    private var finished = false
    private var readyContinuation: CheckedContinuation<Void, Error>?

    public init() {}

    /// Starts listening. `port: nil` picks any free port (for tests).
    public func start(port: UInt16? = defaultPort) async throws {
        let parameters = NWParameters.tcp
        parameters.acceptLocalOnly = true
        parameters.allowLocalEndpointReuse = true
        let nwPort = port.flatMap { NWEndpoint.Port(rawValue: $0) } ?? .any
        let listener = try NWListener(using: parameters, on: nwPort)
        self.listener = listener

        listener.newConnectionHandler = { [weak self] connection in self?.handle(connection) }

        try await withCheckedThrowingContinuation { (ready: CheckedContinuation<Void, Error>) in
            readyContinuation = ready   // set before start(), then only touched on `queue`
            listener.stateUpdateHandler = { [weak self, weak listener] state in
                guard let self else { return }
                switch state {
                case .ready:
                    self.port = listener?.port?.rawValue ?? 0
                    self.resumeReady(nil)
                case .failed(let error):
                    let wrapped = Self.describe(error, port: port)
                    self.resumeReady(wrapped)
                    self.finish(.failure(wrapped))
                case .cancelled:
                    self.resumeReady(CancellationError())
                default:
                    break
                }
            }
            listener.start(queue: queue)
        }
    }

    /// Waits until the browser hits the callback URL; returns the full callback URL.
    public func waitForCallback() async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                if let result = self.pendingResult {
                    self.pendingResult = nil
                    continuation.resume(with: result)
                } else {
                    self.continuation = continuation
                }
            }
        }
    }

    /// Stops listening; a pending `waitForCallback()` throws `CancellationError`.
    public func stop() {
        queue.async {
            self.listener?.cancel()
            self.listener = nil
            self.finish(.failure(CancellationError()))
        }
    }

    // MARK: - Private (on `queue`)

    private func resumeReady(_ error: Error?) {
        guard let ready = readyContinuation else { return }
        readyContinuation = nil
        if let error { ready.resume(throwing: error) } else { ready.resume() }
    }

    private func finish(_ result: Result<URL, Error>) {
        guard !finished else { return }
        finished = true
        if let continuation {
            self.continuation = nil
            continuation.resume(with: result)
        } else {
            pendingResult = result
        }
    }

    private func handle(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, _, _ in
            guard let self else { connection.cancel(); return }
            let request = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            // "GET /callback?code=…&state=… HTTP/1.1"
            let parts = request.split(separator: "\r\n").first?.split(separator: " ") ?? []
            let target = parts.count >= 2 ? String(parts[1]) : ""

            guard parts.first == "GET", target.hasPrefix(Self.callbackPath),
                  let url = URL(string: "http://localhost:\(self.port)\(target)") else {
                self.respond(connection, status: "404 Not Found", body: "Not found")
                return
            }
            let succeeded = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.contains { $0.name == "code" } ?? false
            self.respond(connection, status: "200 OK", body: Self.page(success: succeeded), html: true)
            self.finish(.success(url))
            self.listener?.cancel()
            self.listener = nil
        }
    }

    private func respond(_ connection: NWConnection, status: String, body: String, html: Bool = false) {
        let bodyData = Data(body.utf8)
        let head = "HTTP/1.1 \(status)\r\n"
            + "Content-Type: \(html ? "text/html" : "text/plain"); charset=utf-8\r\n"
            + "Content-Length: \(bodyData.count)\r\n"
            + "Cache-Control: no-store\r\n"
            + "Connection: close\r\n\r\n"
        connection.send(content: Data(head.utf8) + bodyData, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    private static func describe(_ error: NWError, port: UInt16?) -> Error {
        if case .posix(let code) = error, code == .EADDRINUSE {
            return ESIError("Port \(port ?? 0) is already in use, so the login can't complete. Quit whatever is using it and try again.")
        }
        return ESIError("Couldn't start the login listener: \(error.localizedDescription)")
    }

    static func page(success: Bool) -> String {
        let title = success ? "You're logged in" : "Login not completed"
        let message = success
            ? "EVE ETA is now connected to your character. You can close this tab."
            : "The login was cancelled or denied. You can close this tab and try again from EVE ETA."
        let mark = success ? "✓" : "!"
        return """
        <!doctype html>
        <html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
        <title>EVE ETA – \(title)</title>
        <style>
          :root { color-scheme: light dark; --bg: #f5f5f7; --fg: #1d1d1f; --muted: #6e6e73; --card: #fff; --accent: \(success ? "#30a14e" : "#d70015"); }
          @media (prefers-color-scheme: dark) { :root { --bg: #111214; --fg: #f5f5f7; --muted: #a1a1a6; --card: #1c1c1f; } }
          body { margin: 0; min-height: 100vh; display: grid; place-items: center; background: var(--bg); color: var(--fg);
                 font: 16px/1.5 -apple-system, BlinkMacSystemFont, "Helvetica Neue", sans-serif; }
          main { background: var(--card); padding: 40px 44px; border-radius: 16px; text-align: center; max-width: 380px;
                 margin: 16px; box-shadow: 0 8px 30px rgba(0,0,0,.12); }
          .mark { width: 56px; height: 56px; border-radius: 50%; display: grid; place-items: center; margin: 0 auto 16px;
                  background: var(--accent); color: #fff; font-size: 28px; font-weight: 600; }
          h1 { font-size: 22px; margin: 0 0 8px; }
          p { margin: 0; color: var(--muted); }
        </style></head>
        <body><main><div class="mark">\(mark)</div><h1>\(title)</h1><p>\(message)</p></main></body></html>
        """
    }
}
