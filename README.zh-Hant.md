# PocketBar

[한국어](README.md) · [English](README.en.md) · [日本語](README.ja.md) · [简体中文](README.zh-Hans.md) · [繁體中文](README.zh-Hant.md)

將選單列圖示收入口袋，需要時按一下就能展開。

| 收合 | 展開 |
| :---: | :---: |
| ![已將所選圖示收入口袋](docs/images/collapsed.png) | ![選單列顯示三個範例圖示，下方的獨立列顯示五個範例圖示](docs/images/expanded.png) |

## 安裝

**Apple Silicon · macOS 26 或以上版本**

[下載最新 ZIP](https://github.com/Dev-MJ/PocketBar/releases/latest)，解壓縮後將 `PocketBar.app` 移到「應用程式」資料夾。

也可以透過 Homebrew 安裝。

```sh
brew tap dev-mj/pocketbar https://github.com/Dev-MJ/PocketBar.git
brew trust --cask dev-mj/pocketbar/pocketbar
brew install --cask pocketbar
```

## 初次設定

1. 在口袋上按右鍵，開啟「設定 → 權限設定」，允許輔助使用和螢幕錄製。
2. 按住 ⌘，將想隱藏的圖示拖到分隔線 `│` 左側。
3. 在設定中勾選要隱藏的圖示。按住 ⌘ 將未勾選的圖示拖到分隔線右側。
4. 為各個圖示選擇「選單列」或「獨立列」，再按「收合並預覽」。

## 升級至 0.0.6 後

從 0.0.5 或更早版本升級後，請在「設定」中勾選一次要隱藏的圖示。舊版並未儲存這項選擇，因此圖示一開始可能會展開。

若無法按下「收合並預覽」，請查看橘色標示的項目。按住 ⌘，將要保持顯示的圖示拖到選單列中 `│` 的右側。檢查配置時，口袋圖示會緩慢閃爍。

[更新說明](https://github.com/Dev-MJ/PocketBar/releases) · [隱私權](PRIVACY.md) · [建置與貢獻](CONTRIBUTING.md) · [安全性](SECURITY.md) · [MIT](LICENSE)
