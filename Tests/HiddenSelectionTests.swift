@main
struct HiddenSelectionTests {
  static func main() {
    let first = "com.example.app/status/0", second = "com.example.app/status/1"
    let new = "com.devmj.cadence//0"
    var selection = HiddenSelection()
    precondition(!selection.permits([first], trusted: true))
    selection.set(first, hidden: true)
    precondition(selection.permits([first], trusted: true))
    precondition(!selection.permits([first, second], trusted: true))
    precondition(!selection.permits([first, new], trusted: true))
    precondition(!selection.permits([new, first], trusted: true))
    precondition(!selection.permits([first, first], trusted: true))
    precondition(!selection.permits([first], trusted: false))
    precondition(!selection.permits([], trusted: true))
    selection.set(second, hidden: true)
    var restored = HiddenSelection(selection.keys.sorted())
    precondition(restored.permits([second, first], trusted: true))
    precondition(restored.permits([second], trusted: true))
    restored.set(first, hidden: false)
    precondition(!restored.permits([first], trusted: true))
    precondition(restored.permits([second], trusted: true))
    print("Hidden selection checks passed")
  }
}
