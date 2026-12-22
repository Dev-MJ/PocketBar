# Contributing

Use a Mac with Xcode and the command line tools. Clone the repository, create a branch and keep changes focused. Contributions are offered under the MIT license.

```sh
SIGN_IDENTITY=- ./build.sh
zsh Tests/unit.sh
```

The local ad hoc signature is useful for a build check. For repeated UI testing, use a stable signing identity and grant permissions only after reviewing the code.

Quit PocketBar before running `zsh Tests/localizations.sh` or `zsh Tests/run.sh --all`. They use a separate test bundle with the same app identifier, so do not run the production app at the same time. UI tests need an unlocked desktop, Accessibility, Screen Recording, and at least two readable icons left of the divider. The tests control the pointer, send clicks and keystrokes and save screenshots under `build/tests/`. Avoid touching the mouse or keyboard during the run.

Describe the macOS version, display arrangement, steps, expected result, and tests run in the pull request. Redact screenshots. Keep all five localizations in sync.

## Notarized macOS releases

Use a Mac with a valid Developer ID Application certificate and its private key in Keychain. Keep credentials out of the repository and shell history. Choose one authentication method.

- For an App Store Connect API key, set `NOTARY_KEY_PATH` to the local .p8 file path and `NOTARY_KEY_ID` to its ID. Set `NOTARY_ISSUER` for a team key only.
- For a Keychain profile, save credentials interactively once with `xcrun notarytool store-credentials PocketBar`.

Run `zsh Tools/package.sh --notarize` to sign with Hardened Runtime and a secure timestamp, submit the ZIP to Apple, staple the ticket to the app, and verify the extracted archive. Set `NOTARY_PROFILE` to use an existing profile or `DEVELOPER_ID` to select a specific certificate by its SHA-1 fingerprint. The script prints the submission record path for troubleshooting.

Use the ZIP and matching SHA-256 file under `build/releases/notarized/` only after the command succeeds. The default `zsh Tools/package.sh` builds an ad hoc archive locally without submitting it to Apple.
