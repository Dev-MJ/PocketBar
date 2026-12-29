import Foundation

@main
struct UpdateCheckerTests {
  static func main() {
    precondition(UpdateChecker.isNewer(remote: "v0.0.3", than: "0.0.2"))
    precondition(UpdateChecker.isNewer(remote: "0.1.0", than: "0.0.9"))
    precondition(UpdateChecker.isNewer(remote: "v1.0", than: "0.9.9"))
    precondition(!UpdateChecker.isNewer(remote: "v0.0.2", than: "0.0.2"))
    precondition(!UpdateChecker.isNewer(remote: "v0.0.1", than: "0.0.2"))
    precondition(!UpdateChecker.isNewer(remote: "invalid", than: "0.0.2"))

    let newerJSON = """
      {"tag_name":"v0.0.3","html_url":"https://github.com/Dev-MJ/PocketBar/releases/tag/v0.0.3","draft":false,"prerelease":false}
      """.data(using: .utf8)!
    let info = UpdateChecker.parseRelease(newerJSON, currentVersion: "0.0.2")
    precondition(info?.version == "0.0.3")
    let archive = URL(string: "https://github.com/Dev-MJ/PocketBar/releases/download/v0.0.3/PocketBar-0.0.3-macOS-arm64.zip")!
    precondition(info?.matches(version: "0.0.3", archive: archive) == true)
    precondition(info?.matches(version: "0.0.4", archive: archive) == false)
    precondition(info?.matches(version: "0.0.3", archive: nil) == false)
    let other = URL(string: archive.absoluteString.replacingOccurrences(of: "github.com", with: "example.org"))
    precondition(info?.matches(version: "0.0.3", archive: other) == false)
    let invalid = Data(#"{"tag_name":"v0.0.4+other/path"}"#.utf8)
    precondition(UpdateChecker.parseRelease(invalid, currentVersion: "0.0.2") == nil)

    let sameJSON = """
      {"tag_name":"v0.0.2","html_url":"https://github.com/Dev-MJ/PocketBar/releases/tag/v0.0.2","draft":false,"prerelease":false}
      """.data(using: .utf8)!
    precondition(UpdateChecker.parseRelease(sameJSON, currentVersion: "0.0.2") == nil)

    let prereleaseJSON = """
      {"tag_name":"v0.0.3-beta.1","html_url":"https://github.com/Dev-MJ/PocketBar/releases/tag/v0.0.3-beta.1","draft":false,"prerelease":true}
      """.data(using: .utf8)!
    precondition(UpdateChecker.parseRelease(prereleaseJSON, currentVersion: "0.0.2") == nil)

    let draftJSON = """
      {"tag_name":"v0.0.4","draft":true,"prerelease":false}
      """.data(using: .utf8)!
    precondition(UpdateChecker.parseRelease(draftJSON, currentVersion: "0.0.2") == nil)

    print("Update checker version comparison and release parsing verified")
  }
}
