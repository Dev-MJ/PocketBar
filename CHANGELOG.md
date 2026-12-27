# Changelog

## 0.0.4

- Reserve space for the hidden group at login and retry when macOS is still arranging menu bar items. Preserve the folded preference during temporary expansion.
- Limit captures to the visible status area and reject blank or noisy crops. Retry missing icons at their updated positions and briefly narrow PocketBar’s own controls on displays with a notch to make room.
- Reuse the last successful image of the same running app’s menu item before falling back to its app icon. Cached images stay in memory and can show an earlier status.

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
