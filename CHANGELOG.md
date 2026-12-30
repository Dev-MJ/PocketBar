# Changelog

## Unreleased

- Anchor inline menu bar items directly left of the collapsed divider when always-visible items sit between the divider and Pocket so external displays keep their full inline budget without widening Pocket or displacing icons on notched displays, and make the entire `NotchPocket` hit box clickable.
- Recover status items (such as wide multi-bar meters like RunCat) that macOS 26 temporarily reorders to the right of a notch-obscured divider when opening Settings or folding on a notched display, open Settings on the active menu bar display, and preserve full-alpha icon snapshots across display switches.
- Replace multi-spacer folding with a single off-screen divider (`length = 10000`) so folding and expanding happen in one instant step across notched, wide, and multi-display menu bars without icons drifting left or rebuilding on display switches.
- Capture status bar icons via window-filtered `ScreenCaptureKit` over a transparent background so desktop wallpaper never bleeds through the translucent menu bar into captured icons.
- Keep the pocket clickable beside the notch when `Expand All` pushes both Pocket and an adjacent wide item behind the notch while leaving vacant menu bar space.
- Automatically re-fold after `Expand All` using the configured auto-collapse delay once the pointer leaves the menu bar.
- Defer rapid re-folds until expand finishes settling, support Option-click and deduplicate double-delivered clicks on inactive displays, and refresh the notched pocket overlay across divider transitions.
- Use the native menu bar transition on notched and multi-display setups so captured icons do not appear over the originals when expanding or folding.
- Keep the pocket at its normal width while folding and follow its hidden slot as macOS moves the icons beside the notch.
- Remove the 48-spacer limit that left icons visible on a wide external display when the notched display had room for only narrow spacers.
- Fix a build 7 issue that left 18 icons visible on each of two external displays after folding. macOS saved the divider position at 732 pt, while its measured distance from the right edge was 580 pt. Two placement attempts landed in the same gap, so PocketBar stopped searching early and discarded all 36 spacers.
- Try the saved position first and verify that all spacers sit together beside the divider before saving the folded state. If placement fails, show the original icons and keep the previous preference.
- Add `--saved-position-test` to the UI suite to repeat folding with the saved positions that reproduced the issue.
- Keep the pocket clickable on a notched display when macOS hides its button and leaves the original slot empty after expanding.

## 0.0.5

- Build 7 improves multi-display divider sizing and settled spacer placement across wide, mixed-size, and notched menu bars.
- Build 6 fixes icons remaining visible on wide and mixed-size displays. Folding now uses adjacent temporary spacers sized for the narrowest menu bar.
- Install PocketBar from the PocketBar repository on Apple Silicon Macs running macOS 26 or later.
- Choose Update in the pocket menu to download, verify, install and relaunch using Sparkle. This first upgrade from 0.0.4 or earlier still requires a manual install or Homebrew.
- Verify the signed update feed and archive before extraction. Keep system profiling disabled.

## 0.0.4

- Size the single collapsed divider (`│`) to the widest connected display so hidden icons stay hidden across standard, notch, ultrawide, and multi-monitor menu bars without flickering or auxiliary spacers.
- Keep the pocket button and overlays stable during display changes, notch crowding, rapid clicks, and inactive-display first clicks; overflow inline items to the extra bar when widening on a notched display would relocate the pocket button.
- Limit captures to the visible status area while tolerating slight divider-edge overhang, dismiss stale reveal overlays before re-capturing, retry missing icons, and retain cached snapshots of running apps across temporary unhiding before falling back to the app icon.
- Restore folding at login and retry while macOS is still arranging menu bar items, preserving the folded preference during temporary expansion.

## 0.0.3

- Keep only a single divider (`│`) in the menu bar when expanded and create the auxiliary spacer on demand directly adjacent to `│` when collapsing, preventing icons from being pushed to the far left of the menu bar.
- Size spacers safely within both half-display width and notch `auxiliaryTopRightArea` bounds across standard, notch, ultrawide, and multi-monitor displays.
- Clean up the auxiliary spacer on expand and quit so menu bar positions stay consistent across relaunches.

## 0.0.2

- Add an Extra Bar icon color setting (Automatic, Original, or Custom color picker) so monochrome icons remain legible in both Dark Mode and Light Mode while preserving multicolor icons.
- Periodically check GitHub Releases for newer versions, show a small yellow badge on the pocket icon when an update is available, and add an Update item to the right-click menu that opens the release page.
- Fix inline menu bar placement falling back to the Extra Bar when the spacer is pushed behind a notch or onto another display.

## 0.0.1

- Keep the native pocket icon visible during expansion and refresh its position when displays or Spaces change.
- Reduce background noise in captured menu bar icons.
- Show the running app path in permission guidance and refresh icons after access is granted.

- Sign the release with Developer ID and include Apple’s notarization ticket.
- Add optional launch at login and simplify first-time permission requests.
- Improve icon spacing and account for menu and notch boundaries on crowded menu bars.

- Organize menu bar icons into an inline group and an extra bar with per-item placement.
- Expand and collapse from the pocket button, keep neighboring items visible and pause auto-collapse on hover.
- Use transparent menu bar snapshots and open supported menus below the chosen icon.
- Explain each permission before requesting it.
- Provide Korean, English, Japanese, Simplified Chinese and Traditional Chinese interfaces and guides.
