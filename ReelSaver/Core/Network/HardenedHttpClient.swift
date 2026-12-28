import Foundation

/// Hardened HTTPS / TLS 1.3 URLSession client with strict redirect allowlist validation
/// and strictly in-memory ephemeral cookie storage (never persisted to disk).
final class HardenedHttpClient: NSObject, URLSessionTaskDelegate {
    static let shared = HardenedHttpClient()

    static let browserUserAgent =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"

    private(set) var metadataSession: URLSession!
    private(set) var downloadSession: URLSession!

    override init() {
        super.init()
        let metaConfig = URLSessionConfiguration.ephemeral
        metaConfig.tlsMinimumSupportedProtocolVersion = .TLSv13
        metaConfig.timeoutIntervalForRequest = 20
        metaConfig.timeoutIntervalForResource = 45
        metaConfig.httpCookieAcceptPolicy = .onlyFromMainDocumentDomain
        metaConfig.httpShouldSetCookies = true
        metaConfig.requestCachePolicy = .reloadIgnoringLocalCacheData

        let dlConfig = URLSessionConfiguration.ephemeral
        dlConfig.tlsMinimumSupportedProtocolVersion = .TLSv13
        dlConfig.timeoutIntervalForRequest = 45
        dlConfig.timeoutIntervalForResource = 600
        dlConfig.httpCookieAcceptPolicy = .onlyFromMainDocumentDomain
        dlConfig.httpShouldSetCookies = true

        self.metadataSession = URLSession(configuration: metaConfig, delegate: self, delegateQueue: nil)
        self.downloadSession = URLSession(configuration: dlConfig, delegate: self, delegateQueue: nil)
    }

    func clearInMemoryCookies() {
        metadataSession.configuration.httpCookieStorage?.cookies?.forEach {
            metadataSession.configuration.httpCookieStorage?.deleteCookie($0)
        }
        downloadSession.configuration.httpCookieStorage?.cookies?.forEach {
            downloadSession.configuration.httpCookieStorage?.deleteCookie($0)
        }
    }

    func fetchData(
        urlString: String,
        method: String = "GET",
        headers: [String: String] = [:],
        body: Data? = nil,
        maxBytes: Int = 4 * 1024 * 1024
    ) async throws -> (Data, HTTPURLResponse, String) {
        guard UrlValidator.isAllowedNetworkTarget(urlString),
              let url = URL(string: urlString) else {
            throw AppError.untrustedHost
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        for (k, v) in headers {
            request.setValue(v, forHTTPHeaderField: k)
        }

        do {
            let (data, response) = try await metadataSession.data(for: request)
            guard let httpResp = response as? HTTPURLResponse else {
                throw AppError.networkError
            }
            let finalUrl = httpResp.url?.absoluteString ?? urlString
            guard UrlValidator.isAllowedNetworkTarget(finalUrl) else {
                throw AppError.untrustedHost
            }
            let capped = data.count > maxBytes ? data.prefix(maxBytes) : data
            return (Data(capped), httpResp, finalUrl)
        } catch let appErr as AppError {
            throw appErr
        } catch {
            throw AppError.networkError
        }
    }

    // Strict redirect validation: blocks HTTP downgrade or redirects to untrusted hosts
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard let nextUrl = request.url?.absoluteString,
              UrlValidator.isAllowedNetworkTarget(nextUrl) else {
            completionHandler(nil)
            return
        }
        var sanitized = request
        sanitized.setValue(nil, forHTTPHeaderField: "Authorization")
        sanitized.setValue(nil, forHTTPHeaderField: "X-API-Key")
        completionHandler(sanitized)
    }
}
