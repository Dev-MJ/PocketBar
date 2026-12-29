# PocketBar

[한국어](README.md) · [English](README.en.md) · [日本語](README.ja.md) · [简体中文](README.zh-Hans.md) · [繁體中文](README.zh-Hant.md)

メニューバーのアイコンをポケットにしまい、必要なときにワンクリックで取り出せます。

| 折りたたみ時 | 展開時 |
| :---: | :---: |
| ![選択したアイコンをポケットに収納した状態](docs/images/collapsed.png) | ![サンプルアイコンをメニューバーに3個、下の別のバーに5個表示した状態](docs/images/expanded.png) |

## インストール

**Apple Silicon · macOS 26 以降**

[最新の ZIP をダウンロード](https://github.com/Dev-MJ/PocketBar/releases/latest)して展開し、`PocketBar.app` を「アプリケーション」に移動します。

Homebrew でもインストールできます。

```sh
brew tap dev-mj/pocketbar https://github.com/Dev-MJ/PocketBar.git
brew trust --cask dev-mj/pocketbar/pocketbar
brew install --cask pocketbar
```

## 初期設定

1. ポケットを右クリックし、「設定」→「権限設定」でアクセシビリティと画面収録を許可します。
2. ⌘ キーを押しながら、隠したいアイコンを区切り線 `│` の左へドラッグします。
3. アイコンごとに「メニューバー」か「別バー」を選び、「折りたたんでプレビュー」をクリックします。

[リリースノート](https://github.com/Dev-MJ/PocketBar/releases) · [プライバシー](PRIVACY.md) · [ビルドと貢献](CONTRIBUTING.md) · [セキュリティ](SECURITY.md) · [MIT](LICENSE)
