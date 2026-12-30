import Foundation

public enum APIError: Error, LocalizedError, Sendable {
    case invalidURL
    case offline
    case httpStatus(Int)
    case decodingFailed

    public var errorDescription: String? {
        switch self {
        case .invalidURL: "Invalid server address."
        case .offline: "Working offline — changes are saved locally."
        case .httpStatus(let code): "Server returned status \(code)."
        case .decodingFailed: "Could not read server response."
        }
    }
}

public protocol TakalAPIClientProtocol: Sendable {
    func checkHealth() async -> Bool
    func sendMutation(
        method: String,
        path: String,
        body: Data?,
        idempotencyKey: String
    ) async throws
}

public final class APIClient: TakalAPIClientProtocol, Sendable {
    private let baseURL: URL
    private let session: URLSession
    private let keychain: KeychainStoring

    public init(
        baseURL: URL = URL(string: "http://127.0.0.1:8000/api/v1")!,
        session: URLSession = .shared,
        keychain: KeychainStoring
    ) {
        self.baseURL = baseURL
        self.session = session
        self.keychain = keychain
    }

    public func checkHealth() async -> Bool {
        let url = baseURL.appendingPathComponent("health")
        var request = URLRequest(url: url)
        request.timeoutInterval = 2.0
        do {
            let (_, response) = try await session.data(for: request)
            return (response as? HTTPURLResponse)?.statusCode == 200
        } catch {
            return false
        }
    }

    public func sendMutation(
        method: String,
        path: String,
        body: Data?,
        idempotencyKey: String
    ) async throws {
        let sanitizedPath = path.hasPrefix("/") ? String(path.dropFirst()) : path
        let url = baseURL.appendingPathComponent(sanitizedPath)
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 4.0
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(idempotencyKey, forHTTPHeaderField: "X-Idempotency-Key")
        if let token = keychain.loadToken(forKey: "session_jwt") {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = body

        do {
            let (_, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw APIError.offline
            }
            guard (200...299).contains(http.statusCode) else {
                throw APIError.httpStatus(http.statusCode)
            }
        } catch let apiError as APIError {
            throw apiError
        } catch {
            throw APIError.offline
        }
    }
}
