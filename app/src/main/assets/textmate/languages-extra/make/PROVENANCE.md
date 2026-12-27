# make.tmLanguage.json

Vendored. Not written here, and not modified here.

- Upstream: `microsoft/vscode`, `extensions/make/syntaxes/make.tmLanguage.json`
- Fetched from: https://raw.githubusercontent.com/microsoft/vscode/main/extensions/make/syntaxes/make.tmLanguage.json
- Fetched on: 2026-12-27, branch `main`
- License: MIT (Visual Studio Code)
- Copied unmodified: 13,193 bytes, sha256 `09c59caddf7731489e43c03f3aaa117785618753dd37f53c023590c531f12379`
- Declares: `source.makefile`, the scope `ConfigNames` maps `Makefile`/`makefile`/`GNUmakefile` to, the extension table maps
  `.mk` and `.make` to, and `CommentSyntax` answers `# ` for.

The one external include is `$self`, which is how the grammar refers to its own repository; it is not a dependency on
another grammar, and the same include ships in the vendored css, ruby and cpp grammars already.

Why this one: a Makefile has no extension, so the extension table cannot answer it, and `ConfigNames` returned null - the
file was grey, its `Ctrl+/` did nothing, and the status line said it had no grammar. It is the last of the extension-less
files a Python or shell developer opens every day that had no language.
