# Contributing

Use a Mac with Xcode and the command line tools. Clone the repository, create a branch and keep changes focused. Contributions are offered under the MIT license.

```sh
SIGN_IDENTITY=- ./build.sh
zsh Tests/unit.sh
```

The local ad hoc signature is useful for a build check. For repeated UI testing, use a stable signing identity and grant permissions only after reviewing the code.

Quit PocketBar before running `zsh Tests/localizations.sh` or `zsh Tests/run.sh --all`. They use a separate test bundle with the same app identifier, so do not run the production app at the same time. UI tests need an unlocked desktop, Accessibility, Screen Recording, and at least two readable icons left of the divider. The tests control the pointer, send clicks and keystrokes and save screenshots under `build/tests/`. Avoid touching the mouse or keyboard during the run.

Describe the macOS version, display arrangement, steps, expected result, and tests run in the pull request. Redact screenshots. Keep all five localizations in sync.
