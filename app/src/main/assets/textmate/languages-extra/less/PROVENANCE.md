# less.tmLanguage.json

Vendored. Not written here, and not modified here.

- Upstream: `microsoft/vscode`, `extensions/less/syntaxes/less.tmLanguage.json`
- Fetched from: https://raw.githubusercontent.com/microsoft/vscode/main/extensions/less/syntaxes/less.tmLanguage.json
- Fetched on: 2026-12-27, branch `main`
- License: MIT (Visual Studio Code)
- Copied unmodified: 144,346 bytes, sha256 `7fe291c887e1bd51cef76efec09b03acdf62e2f28dae1260f358240372c16de9`
- Declares: `source.css.less`, the scope `Syntax.kt` maps `.less` to and the one `CommentSyntax.kt` answers `// ` and `/* */` for.

Its only external include is `$self`, the grammar's reference to its own repository.

Why this one: the app colours plain CSS and had no grammar for its two preprocessors, so a .scss or .less file - the form
most projects actually keep - opened grey while the compiled .css beside it was coloured.
