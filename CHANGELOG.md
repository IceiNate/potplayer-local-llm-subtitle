# Changelog

All notable changes to this project are documented here.
This project follows [Semantic Versioning](https://semver.org/).

## [1.0.0] — 2026-12-06

Initial public release.

### Added

- `SubtitleTranslate - Ollama.as` — an AngelScript subtitle translation plugin
  for PotPlayer that talks to a local Ollama server over `/api/generate`.
- Source language list with auto-detect, target language list covering the
  common subtitle pairs.
- Rolling context buffer (last 3 line pairs, 300 characters each) so character
  names and honorifics stay consistent between lines.
- Login dialog doubles as configuration: URL in the user field, model name in
  the password field, with sane defaults when both are empty.
- `keep_alive: "30m"` on every request so the model stays resident and the
  second subtitle onward is fast.
- Extended host timeout (`HostIncTimeOut`) to survive a cold model load.
- Documentation: README, PRIVACY, SECURITY, LEGAL.

### Notes

- Non-thinking models only. Reasoning models emit a reasoning block that
  consumes the token budget before the translation, so the plugin gets an empty
  reply. Documented in the README.
