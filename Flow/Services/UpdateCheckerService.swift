import Foundation
#if canImport(Observation)
import Observation
#endif

public struct GitHubReleaseAssetInfo: Codable, Equatable, Sendable {
    public let name: String
    public let size: Int
    public let browserDownloadURL: String

    enum CodingKeys: String, CodingKey {
        case name
        case size
        case browserDownloadURL = "browser_download_url"
    }

    public var formattedSize: String {
        let mb = Double(size) / (1024.0 * 1024.0)
        return String(format: "%.2f MB", mb)
    }
}

public struct GitHubReleaseResponse: Codable, Equatable, Sendable {
    public let tagName: String
    public let name: String?
    public let body: String?
    public let htmlURL: String
    public let publishedAt: String?
    public let assets: [GitHubReleaseAssetInfo]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlURL = "html_url"
        case publishedAt = "published_at"
        case assets
    }

    public var cleanVersion: String {
        tagName.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
    }

    public var ipaAsset: GitHubReleaseAssetInfo? {
        assets.first { $0.name.lowercased().hasSuffix(".ipa") }
    }
}

public enum UpdateCheckStatus: Equatable, Sendable {
    case idle
    case checking
    case upToDate(latestTag: String, releaseURL: String)
    case updateAvailable(release: GitHubReleaseResponse)
    case failed(message: String)
}

@MainActor
@Observable
public final class UpdateCheckerService {
    public static let shared = UpdateCheckerService()

    public private(set) var status: UpdateCheckStatus = .idle
    public private(set) var lastCheckedAt: Date?

    public let repoOwner = "Anymoice"
    public let repoName = "Flow"
    public let repositoryHomeURL = "https://github.com/Anymoice/Flow"

    private init() {}

    public var currentAppVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.5.0"
    }

    public var currentBuildNumber: String {
        (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "5"
    }

    public func checkLatestRelease() async {
        status = .checking

        var comps = URLComponents()
        comps.scheme = "https"
        comps.host = "api.github.com"
        comps.path = "/repos/\(repoOwner)/\(repoName)/releases/latest"

        guard let url = comps.url else {
            status = .failed(message: "无效的仓库更新地址")
            return
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Flow-iOS/\(currentAppVersion)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                status = .failed(message: "无法解析服务器响应")
                return
            }

            if http.statusCode == 404 {
                lastCheckedAt = Date()
                status = .upToDate(
                    latestTag: "v\(currentAppVersion)",
                    releaseURL: repositoryHomeURL
                )
                return
            }

            guard (200..<300).contains(http.statusCode) else {
                status = .failed(message: "GitHub 接口返回状态码 \(http.statusCode)")
                return
            }

            let release = try JSONDecoder().decode(GitHubReleaseResponse.self, from: data)
            lastCheckedAt = Date()

            if Self.isRemoteVersionNewer(remote: release.cleanVersion, current: currentAppVersion) {
                status = .updateAvailable(release: release)
            } else {
                status = .upToDate(latestTag: release.tagName, releaseURL: release.htmlURL)
            }
        } catch {
            status = .failed(message: error.localizedDescription)
        }
    }

    public static func isRemoteVersionNewer(remote: String, current: String) -> Bool {
        let rParts = remote.split(separator: ".").map { Int($0) ?? 0 }
        let cParts = current.split(separator: ".").map { Int($0) ?? 0 }
        let maxLen = max(rParts.count, cParts.count)
        for i in 0..<maxLen {
            let rv = i < rParts.count ? rParts[i] : 0
            let cv = i < cParts.count ? cParts[i] : 0
            if rv > cv { return true }
            if rv < cv { return false }
        }
        return false
    }
}
