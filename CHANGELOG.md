# Changelog

## Unreleased

## 0.0.7

- Pre-restore hidden menu bar items behind per-display covers when opening PocketBar so dynamic menus and popups open immediately on screen without exposing the original icons.
- Track floating popup windows to auto-hide PocketBar without moving the original item, avoid live popups on reopen, and keep native menus above PocketBar.
- Skip wallpaper composite fallback on inactive mirrored captures.
- Show the current app version in the Settings window footer.

## 0.0.6

- Choose which icons to hide in Settings. After upgrading from 0.0.5 or earlier, make this selection once. PocketBar keeps the menu bar expanded if it detects an unchecked icon in the hidden area.
- Settings highlights icons to move to the right of the divider and enables Collapse & Preview when the layout is ready.
- Keep the menu bar still during placement checks and pulse the pocket icon. Use each display’s own menu bar region and account for the camera housing.
- Split wide dividers on macOS 27 to improve folding across displays of different sizes.

## 0.0.5

- Build 8 uses a single off-screen divider for faster folding and expanding across wide, notched, and multiple displays. It fixes icons remaining visible after folding, keeps the pocket clickable near the notch, and restores automatic folding after Expand All.
- Capture menu bar icons with transparent backgrounds and retain their opacity when switching displays. Open Settings on the active menu bar display.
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
