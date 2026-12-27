# ignore.tmLanguage.json

Vendored. Not written here, and not modified here.

- Upstream: `microsoft/vscode`, `extensions/git-base/syntaxes/ignore.tmLanguage.json`
- Fetched from: https://raw.githubusercontent.com/microsoft/vscode/main/extensions/git-base/syntaxes/ignore.tmLanguage.json
- Fetched on: 2026-12-27, branch `main`
- License: MIT (Visual Studio Code)
- Copied unmodified: 145 bytes, sha256 `1a3ed223e92899c46954118389f941dd2567bf8f8cfdb99e591e4ed74079f3aa`
- Declares: `source.ignore`, the scope `ConfigNames` maps the ignore file names to and the one `CommentSyntax` answers `# ` for.

This grammar is one pattern: a line starting with `#` is a comment. That is the whole language of a .gitignore file - the
rest of it is patterns the editor must not colour, because a glob is not code and painting one as code is worse than
leaving it plain. The file is here because the alternative was a .gitignore that was grey and whose Ctrl+/ did nothing,
and because the status line had no name for it.

No `fileTypes`: an ignore file has no extension. It is recognised by its whole name, which is `ConfigNames`, not the
extension table.
