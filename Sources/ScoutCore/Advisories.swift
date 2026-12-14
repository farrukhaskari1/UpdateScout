import Foundation

/// Only explicitly requested package identifiers and installed versions go to OSV.
package enum Advisories {
    package struct Candidate: Hashable, Codable, Sendable {
        package struct Package: Hashable, Codable, Sendable {
            package let name, ecosystem: String
        }
        package let package: Package
        package let version: String
        package var label: String { "\(package.ecosystem) · \(package.name) \(version)" }

        package init?(_ item: UpdateItem) {
            let ecosystem: String
            switch item.source {
            case .npm: ecosystem = "npm"
            case .cargo: ecosystem = "crates.io"
            case .pip, .pipx, .uv: ecosystem = "PyPI"
            case .gem: ecosystem = "RubyGems"
            case .composer: ecosystem = "Packagist"
            default: return nil
            }
            guard !item.name.isEmpty, Version.isUsable(item.installedVersion) else { return nil }
            package = Package(name: item.name, ecosystem: ecosystem)
            version = item.installedVersion
        }
    }

    package struct Finding: Sendable, Identifiable {
        package let candidate: Candidate
        package let advisory: String
        package var id: String { candidate.label + advisory }
        package var url: URL { URL(string: "https://osv.dev/vulnerability/")!.appending(path: advisory) }
    }

    private struct Response: Decodable {
        struct Row: Decodable {
            struct Advisory: Decodable { let id: String }
            let vulns: [Advisory]?
            let next_page_token: String?
        }
        let results: [Row]
    }

    static func decode(_ data: Data, for batch: [Candidate]) throws -> [Finding] {
        let rows = try JSONDecoder().decode(Response.self, from: data).results
        guard rows.count == batch.count else { throw URLError(.cannotParseResponse) }
        var findings: [Finding] = []
        for (candidate, row) in zip(batch, rows) {
            guard row.next_page_token?.nonEmpty == nil else { throw URLError(.dataLengthExceedsMaximum) }
            for vuln in row.vulns ?? [] {
                guard vuln.id.wholeMatch(of: /[a-zA-Z0-9][a-zA-Z0-9_.-]+/) != nil else {
                    throw URLError(.cannotParseResponse)
                }
                findings.append(Finding(candidate: candidate, advisory: vuln.id))
            }
        }
        return findings
    }

    package static func query(_ candidates: [Candidate]) async throws -> [Finding] {
        var findings = [Finding]()
        for index in stride(from: 0, to: candidates.count, by: 100) {
            try Task.checkCancellation()
            let batch = Array(candidates[index...].prefix(100))
            var request = URLRequest(url: URL(string: "https://api.osv.dev/v1/querybatch")!)
            request.httpMethod = "POST"
            request.timeoutInterval = 30
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(["queries": batch])
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            findings += try decode(data, for: batch)
        }
        return findings
    }
}
