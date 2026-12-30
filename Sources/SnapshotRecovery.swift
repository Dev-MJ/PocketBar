import Cocoa

// Store only the most recent scan's successful crops. Placement keys alone
// survive relaunches, so also check the owning process before reusing an image.
struct SnapshotCache {
  private struct Entry {
    let image: NSImage
    let monochrome: Bool
    let quality: Extra.CaptureQuality
  }

  private struct Key: Hashable {
    let placement: String
    let pid: pid_t
  }

  private var entries = [Key: Entry]()

  mutating func resolve(_ items: [Extra], allowed: Bool) -> [Extra] {
    guard allowed else {
      entries.removeAll()
      return items.map { item in
        var cleared = item
        cleared.snapshot = nil
        cleared.isMonochrome = false
        cleared.captureQuality = .composite
        cleared.usingCachedSnapshot = false
        return cleared
      }
    }
    var next = entries.filter { key, _ in
      kill(key.pid, 0) == 0 || errno == EPERM
    }
    var result = items
    for i in result.indices {
      var pid: pid_t = 0
      guard AXUIElementGetPid(result[i].element, &pid) == .success, pid > 0 else { continue }
      let key = Key(placement: result[i].key, pid: pid)
      if let image = result[i].snapshot {
        if let saved = next[key], saved.quality > result[i].captureQuality {
          result[i].snapshot = saved.image
          result[i].isMonochrome = saved.monochrome
          result[i].captureQuality = saved.quality
          result[i].usingCachedSnapshot = true
        } else {
          next[key] = Entry(
            image: image, monochrome: result[i].isMonochrome, quality: result[i].captureQuality)
        }
      } else if let saved = next[key] {
        result[i].snapshot = saved.image
        result[i].isMonochrome = saved.monochrome
        result[i].captureQuality = saved.quality
        result[i].usingCachedSnapshot = true
      }
    }
    entries = next
    return result
  }
}

extension PocketBar {
  // Capture only missing images on a retry. Re-read AX coordinates after
  // layout settles, but keep the original frames for placement and animation.
  func captureIcons(
    _ items: [Extra], menu: CGRect, area: CGRect, mirror: Bool = false,
    activeArea: CGRect? = nil, valid: @escaping () -> Bool,
    completion: @escaping ([Extra]) -> Void
  ) {
    func runMirrorCapture(_ base: [Extra], done: @escaping ([Extra]) -> Void) {
      Extra.capture(base, screen: area, mirror: mirror) { first in
        guard valid(), first.contains(where: {
          $0.snapshot == nil
            && ($0.rect.isEmpty || CaptureBounds.capturableRect($0.captureRect ?? $0.rect, in: area) != nil)
        }),
          CGPreflightScreenCaptureAccess()
        else {
          done(first)
          return
        }
        self.after(0.18) {
          guard valid() else { done(first); return }
          Extra.retryMissing(
            first, menu: menu, area: area, mirror: mirror, valid: valid, completion: done)
        }
      }
    }
    if mirror, let activeArea, !activeArea.isNull, !activeArea.isEmpty {
      let activeIndices = items.indices.filter {
        items[$0].captureRect == nil
          && CaptureBounds.capturableRect(items[$0].rect, in: activeArea) != nil
      }
      if !activeIndices.isEmpty {
        let activeItems = activeIndices.map { items[$0] }
        Extra.capture(activeItems, screen: activeArea, mirror: false) { activeCaptured in
          guard valid() else { completion(items); return }
          var merged = items
          for (idx, item) in zip(activeIndices, activeCaptured) {
            merged[idx].snapshot = item.snapshot
            merged[idx].isMonochrome = item.isMonochrome
            merged[idx].captureQuality = item.captureQuality
          }
          let mirrorIndices = merged.indices.filter { merged[$0].snapshot == nil && merged[$0].captureRect != nil }
          guard !mirrorIndices.isEmpty else { completion(merged); return }
          let mirrorSubset = mirrorIndices.map { merged[$0] }
          runMirrorCapture(mirrorSubset) { mirrorCaptured in
            var final = merged
            for (idx, item) in zip(mirrorIndices, mirrorCaptured) {
              final[idx].snapshot = item.snapshot
              final[idx].isMonochrome = item.isMonochrome
              final[idx].captureQuality = item.captureQuality
            }
            completion(final)
          }
        }
        return
      }
    }
    runMirrorCapture(items, done: completion)
  }

  // Temporarily shrink only our own two slots. MenuBarAgent can then move
  // another item past the notch without any Command-drag or reordering.
  func recoverNotchIcons(
    _ items: [Extra], menu: CGRect, rightArea: CGRect?, ticket: Int,
    completion: @escaping ([Extra]) -> Void
  ) {
    guard items.contains(where: { $0.snapshot == nil }),
      CGPreflightScreenCaptureAccess(), NSEvent.pressedMouseButtons == 0
    else { completion(items); return }
    let valid = {
      self.generation == ticket && self.scanning && self.compactingSlots
        && self.toggle.button?.window?.screen?.auxiliaryTopRightArea == rightArea
        && NSEvent.pressedMouseButtons == 0
    }
    compactingSlots = true
    marker.length = 0
    toggle.length = 0
    func finish(_ result: [Extra]) {
      guard self.generation == ticket, self.compactingSlots else { return }
      self.restoreCaptureSlots()
      self.after(0.22) {
        if self.generation == ticket { completion(result) }
      }
    }
    // Restore even if an AX client or ScreenCaptureKit stops responding.
    after(1.2) { finish(items) }
    after(0.22) {
      guard valid(), let divider = self.marker.button?.window?.frame,
        let anchor = self.toggle.button?.window, let screen = anchor.screen,
        let primary = NSScreen.screens.first,
        CaptureBounds.menuBar(screen: screen.frame, primaryTop: primary.frame.maxY,
          slot: anchor.frame) == menu,
        divider.maxY == anchor.frame.maxY, divider.maxX <= anchor.frame.minX + 1
      else { finish(items); return }
      let area = CaptureBounds.captureArea(
        menu: menu, rightArea: rightArea, dividerX: divider.minX)
      let settled = { valid() && self.marker.button?.window?.frame == divider }
      Extra.retryMissing(items, menu: menu, area: area, valid: settled) { result in
        finish(settled() ? result : items)
      }
    }
  }

  func restoreCaptureSlots() {
    guard compactingSlots else { return }
    compactingSlots = false
    toggle.length = Self.toggleWidth
    marker.length = 12
  }
}
