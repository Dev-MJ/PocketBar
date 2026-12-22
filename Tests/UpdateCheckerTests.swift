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
    precondition(info?.url.absoluteString == "https://github.com/Dev-MJ/PocketBar/releases/tag/v0.0.3")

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
