# groovy.tmLanguage.json

Vendored. Not written here, and not modified here.

- Upstream: `microsoft/vscode`, `extensions/groovy/syntaxes/groovy.tmLanguage.json`
- Fetched from: https://raw.githubusercontent.com/microsoft/vscode/main/extensions/groovy/syntaxes/groovy.tmLanguage.json
- Fetched on: 2026-12-27, branch `main`
- License: MIT (Visual Studio Code)
- Copied unmodified: 29,124 bytes, sha256 `7e61dc6646a8e931d838d0fc62fc3408749f21aeeb989431b87d49c51b559b5f`
- Declares: `source.groovy`, the scope `Syntax.kt` maps `.groovy`, `.gradle` and `.gvy` to and the one `CommentSyntax.kt` answers `// ` and `/* */` for.

Registered in `app/src/main/assets/textmate/languages-extra.json` beside the other extra grammars, and listed in
`languages-extra/index.json` with its license and source.

Why this one: `build.gradle` is a Groovy build script and the file an Android developer opens most often, and the app had
no grammar for it - the extension table named neither `.gradle` nor `.groovy`, so both opened as plain text with no
comment syntax. The grammar's own `fileTypes` are `groovy` and `gvy`; `.gradle` is the extension Gradle gives its build
scripts, and it takes the same scope for the same reason vscode maps it there.
