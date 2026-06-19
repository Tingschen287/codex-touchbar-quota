import Foundation

protocol RateLimitClient {
    func readRateLimits(completion: @escaping (Result<Any, Error>) -> Void)
}

final class RateLimitService {
    private let client: RateLimitClient

    init(client: RateLimitClient) {
        self.client = client
    }

    func refresh(completion: @escaping (Result<QuotaSnapshot, Error>) -> Void) {
        client.readRateLimits { result in
            switch result {
            case .success(let value):
                do {
                    let snapshot = try RateLimitParser(now: Date()).parseResult(value)
                    completion(.success(snapshot))
                } catch {
                    completion(.failure(error))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
}
