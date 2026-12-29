# PocketBar 0.0.5

[한국어](README.md) · [English](README.en.md) · [日本語](README.ja.md) · [简体中文](README.zh-Hans.md) · [繁體中文](README.zh-Hant.md)

PocketBar groups hidden icons on macOS 26 and later. Click the pocket button to show some icons in the menu bar and others in a separate bar below it. PocketBar follows your macOS language preferences and supports Korean, English, Japanese, Simplified Chinese and Traditional Chinese.

| Collapsed | Expanded |
| :---: | :---: |
| ![Selected icons tucked into PocketBar](docs/images/collapsed.png) | ![Three sample icons in the menu bar and five in the separate bar below](docs/images/expanded.png) |

## Install

[MIT](LICENSE) · [Privacy](PRIVACY.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md)

### [GitHub Releases](https://github.com/Dev-MJ/PocketBar/releases/latest)

Requires Apple Silicon and macOS 26 or later. The app in the GitHub Releases ZIP is signed with Developer ID and notarized by Apple. Unzip it and move `PocketBar.app` to Applications. You may need to grant permissions again when upgrading from the previous ad hoc build.

### Homebrew

To install with Homebrew, run the command below. If you installed PocketBar manually, quit it and move it out of Applications first.

```sh
brew tap dev-mj/pocketbar https://github.com/Dev-MJ/PocketBar.git
brew trust --cask dev-mj/pocketbar/pocketbar
brew install --cask pocketbar
```

### Updates

On 0.0.4 or earlier, quit and replace the app from the latest ZIP once. Starting with 0.0.5, right-click the pocket and choose **Update** when a release is available. PocketBar downloads, verifies, installs and relaunches automatically.

**0.0.5 build 6** fixes icons remaining visible after collapsing. The first 0.0.5 build cannot detect same-version updates. Use the Homebrew command below or replace the app from the latest ZIP once.

For Homebrew installs, quit PocketBar and run `brew update && brew upgrade --cask --greedy pocketbar` to update.

Only if you installed from the old `dev-mj/tap`, quit the app, run these commands, then follow the Homebrew install steps above. Your preferences are preserved.

```sh
brew uninstall --cask dev-mj/tap/pocketbar
brew untap dev-mj/tap
```

## Get started

1. Open `PocketBar.app`. Right-click the pocket button and choose **Settings**. All original icons appear while you arrange them.
2. Open **Permissions** at the bottom left. Select a permission to see why it’s needed. **Not Now** dismisses the guide without requesting access. The first time, click **Request Access** and follow the macOS prompt. **Open System Settings** takes you to the relevant controls. **Accessibility** lets PocketBar find icons and open menus. **Screen Recording** lets it show the actual menu bar icons. Relaunch if prompted by macOS.
3. Hold ⌘ and drag icons you want to hide to the **left of │**. Keep permanent icons to the right of the pocket button. Leave the gap between the divider and button empty.
4. The list updates automatically. Choose **Extra Bar** (the default) or **Menu Bar** for each icon. You can also set **Extra bar icon color** to **Automatic** (adapts monochrome icons to Light/Dark Mode while preserving multicolor icons), **Original**, or **Custom** with a color picker and live preview. Changes save automatically.
5. Choose **Collapse & Preview** to try the layout. Closing Settings restores the previous expansion state.
6. Enable **Launch PocketBar at login** in Settings to start PocketBar when you sign in.

## Everyday use

- Click the button to collapse the original icons. Click again to show both groups. Menu bar icons appear from right to left and the extra bar fades in below. Overflow moves to the extra bar. Clicking during a group transition reverses it.
- Clicking an icon or closing its menu keeps the groups open. Click the button, an empty area, the desktop or another app to dismiss them, even when **Auto-collapse** is off.
- The timer pauses over the button, either bar or an open menu. A full countdown begins when you leave. In **Settings**, choose 5, 10 (default), 15, 30 or 60 seconds, or **Never**.
- Standard menus open below the clicked icon. PocketBar forwards your selection to the original app. Custom or dynamic menus may differ. If a menu is unavailable, PocketBar invokes the original item. Apps position their own windows.
- Option-click (⌥) or choose **Expand All** from the right-click menu to show the original icons with the same animation. You can then ⌘-drag them. This also works without Accessibility. Right-click to access settings, collapse or expand, or quit.
- PocketBar periodically checks GitHub Releases for newer versions. When an update is available, a small yellow dot appears on the pocket icon and an **Update** item is added to the right-click menu. Choose **Update** to download, verify, install and relaunch automatically.

## Privacy and limitations

PocketBar takes snapshots of the menu bar when opening Settings, updating the list or collapsing icons. Expand and collapse again to refresh changed icons. PocketBar samples the colors above and below each icon to remove the menu bar background. Details with little contrast may fade. PocketBar retries missing icons and may briefly narrow its own button and divider on displays with a notch. It then falls back to the last capture in memory, which may show an older status, and finally to the app icon. Hover for names. PocketBar captures the empty strip after collapse and may capture the area again during direct activation to mask system movement. It uses the system transition with Reduce Motion or without a background image. Images stay in memory and are never saved or transmitted. No audio is recorded.

When collapsed, PocketBar adds temporary spacers to hide icons on the left. Each spacer stays below half the width of every connected display. Expanding restores the divider’s original width and preserves the icon order. Results vary by display layout and macOS version. Placement uses app identity, AXIdentifier and occurrence order. Identical items may swap settings when reordered. Fixed, offscreen or inaccessible items may be missing or fail to open.

## Build and test

Quit PocketBar first. On a Mac with Xcode, run

```sh
./build.sh
zsh Tests/unit.sh
zsh Tests/localizations.sh
open build/PocketBar.app
```

Signing defaults to Apple Development. Set `SIGN_IDENTITY` to use another certificate. Keep the bundle ID and signing identity stable to preserve permissions. The self-check uses temporary items and synthetic images to test hiding, cropping, layout, AXPress and restoration. The localization test repeats it in all five locales.

Quit PocketBar and place at least two accessible icons left of the divider. Run `zsh Tests/run.sh --all`. A separate test app controls the pointer and keyboard and saves partial screenshots to `build/tests/ux-*.png`.

- `--menu-test` checks both bars with a temporary menu in another process.
- `--menu-test --window` checks items that open windows.
- `--hover-test` checks hover, timer reset and outside clicks with a two-second test interval.
- `--refresh-test` checks automatic list updates.
