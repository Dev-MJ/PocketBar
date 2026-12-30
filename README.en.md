# PocketBar

[한국어](README.md) · [English](README.en.md) · [日本語](README.ja.md) · [简体中文](README.zh-Hans.md) · [繁體中文](README.zh-Hant.md)

Tuck away Mac menu bar icons and bring them back with one click.

| Collapsed | Expanded |
| :---: | :---: |
| ![Selected icons tucked into PocketBar](docs/images/collapsed.png) | ![Three sample icons in the menu bar and five in the separate bar below](docs/images/expanded.png) |

## Install

**Apple Silicon · macOS 26 or later**

[Download the latest ZIP](https://github.com/Dev-MJ/PocketBar/releases/latest), unzip it and move `PocketBar.app` to Applications.

Or install with Homebrew.

```sh
brew tap dev-mj/pocketbar https://github.com/Dev-MJ/PocketBar.git
brew trust --cask dev-mj/pocketbar/pocketbar
brew install --cask pocketbar
```

## Get started

1. Right-click the pocket and open **Settings → Permissions**. Allow Accessibility and Screen Recording.
2. Hold ⌘ and drag the icons you want to hide to the left of the `│` divider.
3. Check the icons you want to hide in Settings. Hold ⌘ and drag unchecked icons to the right of the divider.
4. Choose **Menu Bar** or **Extra Bar** for each icon, then click **Collapse & Preview**.

## Upgrading to 0.0.6

If you upgraded from 0.0.5 or earlier, check the icons you want to hide once in **Settings**. Earlier versions did not save this selection, so the icons may start out expanded.

If **Collapse & Preview** is disabled, look for orange rows. Hold ⌘ and drag each icon you want to keep visible to the right of `│` in the menu bar. The pocket pulses while PocketBar checks the layout.

[Release notes](https://github.com/Dev-MJ/PocketBar/releases) · [Privacy](PRIVACY.md) · [Build and contribute](CONTRIBUTING.md) · [Security](SECURITY.md) · [MIT](LICENSE)
