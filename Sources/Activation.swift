import Cocoa

extension PocketBar {
  @objc func activate(_ button: NSButton) {
    guard !closingGroups, extras.indices.contains(button.tag) else { return }
    restartCollapseTimer()
    let item = extras[button.tag]
    let anchor = button.window?.convertToScreen(button.convert(button.bounds, to: nil))
    if let anchor, let source = item.menuElement,
      showAnchored(Extra.menuItems(source), below: anchor)
    {
      return
    }
    activateIndex(button.tag, below: anchor)
  }

  func activateIndex(_ index: Int, below box: CGRect? = nil) {
    guard extras.indices.contains(index), folded, !revealing else { return }
    let item = extras[index]
    if item.open() { return }
    revealing = true
    let ticket = generation
    reveal.holdForActivation(anchor: toggle.button?.window) {
      guard self.generation == ticket, self.revealing else {
        self.reveal.finishMenu()
        return
      }
      self.update()
      self.after(0.08) {
        guard self.generation == ticket else { return }
        if let box, let source = Extra.menuChild(item.element) {
          let entries = Extra.menuItems(source)
          if entries.contains(where: { !$0.title.isEmpty }) {
            self.endReveal()
            _ = self.showAnchored(entries, below: box)
            return
          }
        }
        let accepted = item.open()
        self.after(0.04) {
          guard self.generation == ticket else { return }
          self.endReveal()
          if !accepted { NSSound.beep() }
        }
      }
    }
  }

}
