# scss.tmLanguage.json

Vendored. Not written here, and not modified here.

- Upstream: `microsoft/vscode`, `extensions/scss/syntaxes/scss.tmLanguage.json`
- Fetched from: https://raw.githubusercontent.com/microsoft/vscode/main/extensions/scss/syntaxes/scss.tmLanguage.json
- Fetched on: 2026-12-27, branch `main`
- License: MIT (Visual Studio Code)
- Copied unmodified: 41,799 bytes, sha256 `8f2824a80a7c6fd558fc538ec52d0a7a42a4d7ecb7ddf20d79f0d1f00fa6602b`
- Declares: `source.css.scss`, the scope `Syntax.kt` maps `.scss` to and the one `CommentSyntax.kt` answers `// ` and `/* */` for.

The includes are `source.css#...` repository rules, which resolve inside the css grammar this tree already ships, plus
`source.sassdoc`, which does not ship and leaves sassdoc comments without their inner scopes - the same tolerated
unresolved include the markdown grammar already carries about thirty of.

Why this one: the app colours plain CSS and had no grammar for its two preprocessors, so a .scss or .less file - the form
most projects actually keep - opened grey while the compiled .css beside it was coloured.
