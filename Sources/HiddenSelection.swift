import Foundation

// A display preference (inline / extra bar) is never consent to hide an item.
struct HiddenSelection {
  private(set) var keys: Set<String>

  init(_ saved: [String] = []) {
    keys = Set(saved)
  }

  mutating func set(_ key: String, hidden: Bool) {
    if hidden { keys.insert(key) } else { keys.remove(key) }
  }

  // A single wide status item hides the whole region. Filtering the preview
  // alone would make unselected items disappear from both places.
  func permits(_ candidates: [String], trusted: Bool) -> Bool {
    guard trusted, !candidates.isEmpty else { return false }
    let unique = Set(candidates)
    return unique.count == candidates.count && unique.isSubset(of: keys)
  }
}
