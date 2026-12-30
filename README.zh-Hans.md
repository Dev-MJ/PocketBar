# PocketBar

[한국어](README.md) · [English](README.en.md) · [日本語](README.ja.md) · [简体中文](README.zh-Hans.md) · [繁體中文](README.zh-Hant.md)

把菜单栏图标收进口袋，需要时单击即可展开。

| 收起 | 展开 |
| :---: | :---: |
| ![所选图标已收入口袋](docs/images/collapsed.png) | ![菜单栏显示三个示例图标，下方的独立栏显示五个示例图标](docs/images/expanded.png) |

## 安装

**Apple Silicon · macOS 26 或更高版本**

[下载最新 ZIP](https://github.com/Dev-MJ/PocketBar/releases/latest)，解压后将 `PocketBar.app` 移到“应用程序”文件夹。

也可以通过 Homebrew 安装。

```sh
brew tap dev-mj/pocketbar https://github.com/Dev-MJ/PocketBar.git
brew trust --cask dev-mj/pocketbar/pocketbar
brew install --cask pocketbar
```

## 初次设置

1. 右键点击口袋，打开“设置 → 权限设置”，允许辅助功能和屏幕录制。
2. 按住 ⌘，将要隐藏的图标拖到分隔线 `│` 左侧。
3. 在设置中勾选要隐藏的图标。按住 ⌘ 将未勾选的图标拖到分隔线右侧。
4. 为每个图标选择“菜单栏”或“独立栏”，然后点击“收起并预览”。

## 升级到 0.0.6 后

从 0.0.5 或更早版本升级后，请在“设置”中勾选一次要隐藏的图标。旧版本没有保存此选择，因此图标最初可能处于展开状态。

如果无法点击“收起并预览”，请查看橙色高亮的项目。按住 ⌘，将要保持显示的图标拖到菜单栏中 `│` 的右侧。检查布局时，口袋图标会缓慢闪烁。

[更新说明](https://github.com/Dev-MJ/PocketBar/releases) · [隐私](PRIVACY.md) · [构建与贡献](CONTRIBUTING.md) · [安全](SECURITY.md) · [MIT](LICENSE)
