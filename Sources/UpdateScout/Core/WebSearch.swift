import ScoutCore
import Foundation

enum WebSearch {
    static func releaseURL(for name: String) -> URL? {
        guard let name = name.nonEmpty else { return nil }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "duckduckgo.com"
        components.path = "/"
        components.queryItems = [URLQueryItem(name: "q", value: "\(name) macOS latest stable version official release notes")]
        // Form-style query decoders otherwise interpret a literal + as a space.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return components.url
    }
}
