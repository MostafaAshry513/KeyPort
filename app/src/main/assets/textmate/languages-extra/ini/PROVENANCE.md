# ini.tmLanguage.json

WRITTEN HERE. This is the only grammar in the tree that is not vendored, and it exists to be an alias.

- What it is: a scope name, `source.ini`, whose only pattern is `{"include": "source.toml"}`.
- Why: markdown's grammar asks for `source.ini` in its fenced-code rules, and no grammar in the tree declared that scope,
  so a ```ini block in a document came out with no colouring while a `.ini` FILE was coloured - the same user, the same
  content, two different results depending on where it is pasted. The app already colours INI with the TOML grammar by a
  documented trade (Syntax.CONFIG_BY_EXT), because INI is TOML's ancestor: `[section]`, `key = value`, `#` comments.
- It declares no rules of its own. Adding one would be a second place to keep INI's syntax in step with the grammar that
  already parses it, which is the shape this tree keeps closing.
- Not registered in `Syntax.extToScope`: `.ini` keeps resolving to `source.toml` directly, so nothing about a file's
  colouring or its status line changes. This entry exists so a fence can reach the same grammar a file does.
