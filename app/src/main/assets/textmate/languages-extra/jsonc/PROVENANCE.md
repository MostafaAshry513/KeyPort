# JSONC.tmLanguage.json

Vendored. Not written here, and not modified here.

- Upstream: `microsoft/vscode`, `extensions/json/syntaxes/JSONC.tmLanguage.json`
- Fetched from: https://raw.githubusercontent.com/microsoft/vscode/main/extensions/json/syntaxes/JSONC.tmLanguage.json
- Fetched on: 2026-12-26, branch `main`
- License: MIT (Visual Studio Code)
- Copied unmodified: 5,350 bytes, sha256 `9f927bb3aa53e66efc3cace9d2fa1185822b2adfa3f4a9299e7c078f136e1ee2`
- Declares: `source.json.comments`, the scope `Syntax.kt` maps the `.jsonc` extension to and the one `CommentSyntax.kt` answers `// ` and `/* */` for.

Registered in `app/src/main/assets/textmate/languages-extra.json` beside the other extra grammars, and listed in `languages-extra/index.json` with its license and source.

`source.json` is a different scope and is untouched: a `.json` file has no comments and the chord still refuses one there.
