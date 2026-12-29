import Foundation

struct UpdateInfo: Equatable {
  let version: String

  func matches(version candidate: String, archive: URL?) -> Bool {
    guard version == candidate, let archive else { return false }
    let base = "https://github.com/Dev-MJ/PocketBar/releases/download"
    return archive.absoluteString == "\(base)/v\(version)/PocketBar-\(version)-macOS-arm64.zip"
  }
}

final class UpdateChecker {
  static let endpoint = URL(
    string: "https://api.github.com/repos/Dev-MJ/PocketBar/releases/latest")!
  static let fallbackURL = URL(string: "https://github.com/Dev-MJ/PocketBar/releases/latest")!
  static let checkInterval: TimeInterval = 6 * 60 * 60

  private var timer: Timer?
  private var lastCheckedAt: Date?

  static func normalizedVersion(_ raw: String) -> String {
    var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") {
      trimmed.removeFirst()
    }
    return trimmed
  }

  static func isNewer(remote: String, than current: String) -> Bool {
    let r = parseComponents(remote)
    let c = parseComponents(current)
    guard !r.isEmpty, !c.isEmpty else { return false }
    let count = max(r.count, c.count)
    for i in 0..<count {
      let rv = i < r.count ? r[i] : 0
      let cv = i < c.count ? c[i] : 0
      if rv != cv { return rv > cv }
    }
    return false
  }

  private static func parseComponents(_ raw: String) -> [Int] {
    let cleaned = normalizedVersion(raw)
    let core = cleaned.split(whereSeparator: { $0 == "-" || $0 == "+" }).first.map(String.init) ?? ""
    guard !core.isEmpty else { return [] }
    let parts = core.split(separator: ".")
    var numbers = [Int]()
    for part in parts {
      guard let value = Int(part), value >= 0 else { return [] }
      numbers.append(value)
    }
    return numbers
  }

  static func parseRelease(_ data: Data, currentVersion: String) -> UpdateInfo? {
    struct ReleasePayload: Decodable {
      let tag_name: String
      let draft: Bool?
      let prerelease: Bool?
    }
    guard let payload = try? JSONDecoder().decode(ReleasePayload.self, from: data),
      payload.draft != true, payload.prerelease != true,
      isNewer(remote: payload.tag_name, than: currentVersion)
    else { return nil }
    let version = normalizedVersion(payload.tag_name)
    guard version.range(of: #"^[0-9]+(\.[0-9]+)*$"#, options: .regularExpression) != nil else {
      return nil
    }
    return UpdateInfo(version: version)
  }

  func start(currentVersion: String, onUpdate: @escaping (UpdateInfo?) -> Void) {
    stop()
    DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
      self?.checkNow(currentVersion: currentVersion, onUpdate: onUpdate)
    }
    timer = Timer.scheduledTimer(withTimeInterval: Self.checkInterval, repeats: true) {
      [weak self] _ in
      self?.checkNow(currentVersion: currentVersion, onUpdate: onUpdate)
    }
  }

  func checkIfStale(currentVersion: String, onUpdate: @escaping (UpdateInfo?) -> Void) {
    if let last = lastCheckedAt, Date().timeIntervalSince(last) < Self.checkInterval { return }
    checkNow(currentVersion: currentVersion, onUpdate: onUpdate)
  }

  func stop() {
    timer?.invalidate()
    timer = nil
  }

  func checkNow(currentVersion: String, onUpdate: @escaping (UpdateInfo?) -> Void) {
    lastCheckedAt = Date()
    var request = URLRequest(
      url: Self.endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
    request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
    request.setValue("PocketBar/\(currentVersion)", forHTTPHeaderField: "User-Agent")
    URLSession.shared.dataTask(with: request) { data, response, error in
      guard error == nil, let http = response as? HTTPURLResponse, http.statusCode == 200,
        let data
      else { return }
      let info = Self.parseRelease(data, currentVersion: currentVersion)
      DispatchQueue.main.async { onUpdate(info) }
    }.resume()
  }
}
