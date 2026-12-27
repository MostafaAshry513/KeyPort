# php.tmLanguage.json

Vendored. Not written here, and not modified here.

- Upstream: `microsoft/vscode`, `extensions/php/syntaxes/php.tmLanguage.json`
- Fetched from: https://raw.githubusercontent.com/microsoft/vscode/main/extensions/php/syntaxes/php.tmLanguage.json
- Fetched on: 2026-12-27, branch `main`
- License: MIT (Visual Studio Code)
- Copied unmodified: 143,085 bytes, sha256 `3cb4bd58ec0362d0ae5611740d69de75e6755f85b27dcdcf1c02f8637c23f24c`
- Declares: `source.php`, the scope `Syntax.kt` maps `.php` and `.phtml` to and the one `CommentSyntax.kt` answers `// ` and `/* */` for.

Registered in `app/src/main/assets/textmate/languages-extra.json` beside the other extra grammars, and listed in
`languages-extra/index.json` with its license, source and the scopes it embeds.

Dependencies, all of them already vendored here: the grammar embeds HTML around its tags and PHP inside them, and it
includes `text.html.basic`, `source.css`, `source.js`, `source.json`, `source.sql` and `text.xml`. `source.php` is a
template language, not a standalone one: a `.php` file is HTML with PHP islands in it, which is why it is the one entry
whose `dependsOn` names six scopes rather than one.
