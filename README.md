# PocketBar

[한국어](README.md) · [English](README.en.md) · [日本語](README.ja.md) · [简体中文](README.zh-Hans.md) · [繁體中文](README.zh-Hant.md)

메뉴 막대 아이콘을 주머니에 숨기고, 필요할 때 한 번의 클릭으로 꺼내세요.

| 접힘 | 펼침 |
| :---: | :---: |
| ![선택한 아이콘을 주머니에 접어 둔 모습](docs/images/collapsed.png) | ![예시 아이콘 세 개가 메뉴 막대에, 다섯 개가 별도 바에 표시된 모습](docs/images/expanded.png) |

## 설치

**Apple Silicon · macOS 26 이상**

[최신 ZIP 다운로드](https://github.com/Dev-MJ/PocketBar/releases/latest) 후 압축을 풀고 `PocketBar.app`을 응용 프로그램 폴더로 옮기세요.

또는 Homebrew로 설치하세요.

```sh
brew tap dev-mj/pocketbar https://github.com/Dev-MJ/PocketBar.git
brew trust --cask dev-mj/pocketbar/pocketbar
brew install --cask pocketbar
```

## 처음 설정하기

1. 주머니 버튼을 우클릭하고 **설정 → 권한 설정**에서 손쉬운 사용과 화면 기록을 허용하세요.
2. ⌘ 키를 누른 채 숨길 아이콘을 구분선 `│` 왼쪽으로 드래그하세요.
3. 설정에서 숨길 아이콘을 체크하세요. 체크하지 않은 아이콘은 ⌘ 키를 누른 채 구분선 오른쪽으로 옮기세요.
4. 아이콘마다 **메뉴 막대** 또는 **별도 바**를 선택하고 **접고 미리보기**를 누르세요.

## 0.0.6으로 업데이트한 뒤

0.0.5 이하에서 업데이트했다면 **설정**에서 숨길 아이콘을 한 번 체크하세요. 이전 버전은 숨김 여부를 따로 저장하지 않아 처음에는 아이콘이 펼쳐져 있을 수 있습니다.

**접고 미리보기**가 비활성화되면 주황색으로 강조된 항목을 확인하세요. 계속 표시할 아이콘은 메뉴 막대에서 ⌘ 키를 누른 채 `│` 오른쪽으로 옮기세요. 주머니 아이콘이 깜빡이는 동안에는 PocketBar가 배치를 확인하고 있습니다.

[업데이트 안내](https://github.com/Dev-MJ/PocketBar/releases) · [개인정보](PRIVACY.md) · [빌드 및 기여](CONTRIBUTING.md) · [보안](SECURITY.md) · [MIT](LICENSE)
