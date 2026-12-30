# PocketBar privacy

PocketBar has no accounts, analytics or advertising. It checks the public GitHub Releases API at launch and periodically for new versions. Choosing Update lets Sparkle fetch the signed update feed and ZIP from GitHub Releases, verify them, replace the app and relaunch it. If installation fails, you can open the release page in your browser.

GitHub and its download infrastructure can receive the IP address, request time, requested URL and HTTP headers including the PocketBar version. Sparkle system profiling is disabled. The updater does not upload source code, signing keys, menu contents, screenshots or preferences.

- **Accessibility** lets PocketBar locate status items, read their names and menu entries, and send the actions you choose to their apps. It also reads the foreground app’s menu bounds to avoid covering its menus. Without this permission, Option-click the pocket to expand the original icons.
- **Screen Recording** lets PocketBar take still images of the menu bar for the icons and transitions. It limits the capture region to the status bar and keeps snapshots in memory. The app does not record audio, write snapshots to disk, or send them anywhere. If access is unavailable, app icons are used where possible.
- **Input** events are used for outside clicks, Command-drag, pointer position and auto-collapse. The app does not log typed text.
- **Local preferences** include hidden icon selections, a divider position hint, placement keys (app identifiers, or executable paths when identifiers are unavailable, plus status item identifiers and order), collapse timing, folded state, and whether PocketBar has requested each permission. macOS manages the optional login item. macOS also saves window and status item positions. You can revoke permissions in System Settings → Privacy & Security.

## Developer tests

Only the separate UI test build saves screenshots and diagnostic logs to `build/tests/`. The images can include app names, notifications, or part of another window. Do not share these files without reviewing them. The build directory is ignored by Git.
