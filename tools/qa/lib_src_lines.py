#!/usr/bin/env python3
"""What a source line looks like, in one place, because two checks had two private ideas and both were wrong.

WHY THIS EXISTS. In one evening two checks produced false reds on the same construct. anr_setup_check matched only
`. "$(dirname "$0")/lib/anr.inc.sh"`, so the eleven scripts that write `. "$HERE/lib/anr.inc.sh"` - every one of them
defining HERE from the same dirname two lines above - were reported as never sourcing the library they source. The regex was
widened, and the widening is right: anchored at line start, the literal /lib/anr.inc.sh after the prefix, so it cannot green
a script that sources something else. But the widened regex still accepted only `.` and not `source`, and emitter_args_check
had its own narrower copy of the same idea. A script written `source "$HERE/lib/anr.inc.sh"` is correct shell, sources the
library, and would have been reported as never sourcing it - the identical false red, one keyword out.

WHAT IT DOES. One resolver, used by both: the dot form and the `source` keyword, the four prefix forms the tree writes
($HERE, ${HERE}, $(dirname "$0"), $(dirname "${BASH_SOURCE[0]}")), quoted or bare, and a comment after the path. Each
prefix is the sourcing file's own directory, so every caller resolves the rest the same way. A command substitution is
matched by its balanced close rather than by a pattern per form, because a pattern per form is a pattern that misses the
fifth.

WHAT IT DOES NOT DO. It does not decide whether the path exists, and it does not resolve variables other than the four
prefixes: a path built from anything else comes back as written, so a caller that needs a file can tell it did not resolve
it. That is the difference between "this is not a source line" and "this is a source line I cannot resolve", and the callers
already distinguish them.

USAGE
  python3 tools/qa/lib_src_lines.py --self-test
"""
import os
import re

KEYWORDS = ('.', 'source')
PREFIXES = ('$HERE', '${HERE}', '$(dirname "$0")', '$(dirname "${BASH_SOURCE[0]}")')

# THE KEYWORD IS THE FIRST WORD ON THE LINE, and `source` is a word: `sourced=1` is an assignment, not a source line, and
# `\s+` after the alternation is what tells them apart.
# THE KEYWORD NEED NOT BE THE LINE'S FIRST WORD. `R12_HELPERS_ONLY=1 source "$(dirname "$0")/r12_rows.sh" "$APK" ...` is
# a source line - the env prefix is part of the command - and a reader that required the keyword first reported the file it
# sources as unknown, which is how r12_kotlin_rows.sh's whole include chain went unjudged. The tree already documents this
# class at pty_vline_selftest.sh:79-83, where the fix changed the line and left the reader blind.
_ENV_PREFIX = r'(?:[A-Za-z_][A-Za-z0-9_]*=\S*[^\S\n]+)*'
# HORIZONTAL WHITESPACE ONLY: `\s` matches a newline, and a pattern that crosses lines reads an assignment on
# one line plus a source line on the next as a single env-prefixed source line - reporting the wrong line number,
# which is the one thing a red has to get right.
_LINE = re.compile(r'(?m)^[^\S\n]*' + _ENV_PREFIX + r'(?:\.|source)[^\S\n]+(\S.*)$')


def _first_word(text):
    """The first shell word of `text`, quotes and substitutions kept whole.

    THE PATH IS A WORD, NOT A RUN OF NON-SPACE CHARACTERS. $(dirname "$0") contains a space, so taking the first non-space
    run reads `$(dirname` and resolves nothing; a per-form regex is the same mistake one level up. This reads to the first
    unquoted, unparenthesised whitespace, which is where the shell ends the word - and it stops there, so a source line that
    carries arguments (`. "$HERE/pty_rows.sh" placeholder-apk "$OUT"`) yields the path and ignores the rest.
    """
    out, stack, i, n = [], [], 0, len(text or '')
    while i < n:
        c = text[i]
        if stack:
            top = stack[-1]
            out.append(c)
            if top == 'dq' and c == '"':
                stack.pop()
            elif top == 'sq' and c == "'":
                stack.pop()
            elif isinstance(top, tuple):
                if c == '(':
                    stack[-1] = ('paren', top[1] + 1)
                elif c == ')':
                    if top[1] == 1:
                        stack.pop()
                    else:
                        stack[-1] = ('paren', top[1] - 1)
            i += 1
            continue
        if c in ' \t':
            break
        if c == '"':
            stack.append('dq'); out.append(c); i += 1; continue
        if c == "'":
            stack.append('sq'); out.append(c); i += 1; continue
        if c == '$' and i + 1 < n and text[i + 1] == '(':
            stack.append(('paren', 1)); out.append('$('); i += 2; continue
        out.append(c); i += 1
    return ''.join(out)


def _split_prefix(raw):
    """(prefix, rest) for the path written after the keyword, with one surrounding pair of quotes removed.

    Every prefix the tree writes means "the sourcing file's own directory", so it becomes './' and the caller resolves the
    remainder against that directory - the same join for all four, which is the point of having one resolver.
    """
    if len(raw) >= 2 and raw[0] == '"' and raw[-1] == '"':
        raw = raw[1:-1]
    if raw.startswith('$('):
        depth = 0
        for i, ch in enumerate(raw):
            if ch == '(':
                depth += 1
            elif ch == ')':
                depth -= 1
                if depth == 0:
                    return '$(...)', '.' + raw[i + 1:]
        return None, raw          # an unbalanced substitution is not a path this can resolve
    for pre in ('${HERE}', '$HERE'):
        if raw.startswith(pre):
            return pre, '.' + raw[len(pre):]
    return '', raw


def iter_sources(src):
    """(line_number, prefix, path_relative_to_the_sourcing_file) for every source line, in order."""
    out = []
    for m in _LINE.finditer(src or ''):
        prefix, rest = _split_prefix(_first_word(m.group(1).strip()))
        if prefix is None:
            continue
        out.append((src[:m.start()].count('\n') + 1, prefix, rest))
    return out


def resolves_to(src, path):
    """The line numbers in src whose sourced path is exactly `path`, relative to the sourcing file's directory."""
    want = os.path.normpath(path)
    return [n for n, _p, rest in iter_sources(src) if os.path.normpath(rest) == want]


def sources(src, path):
    """True when src sources `path`, in any of the forms this resolver knows."""
    return bool(resolves_to(src, path))


def self_test():
    fails = 0

    def case(name, ok, detail=''):
        nonlocal fails
        print(('  PASS  ' if ok else '  FAIL  ') + name + ('' if ok else '   ' + str(detail)))
        if not ok:
            fails += 1

    # EVERY KEYWORD TIMES EVERY PREFIX. Eight combinations, each a line the tree could plausibly hold, each resolving to
    # the same path - this is the case that would have caught both false reds, and the reason the resolver exists.
    for kw in KEYWORDS:
        for pre in PREFIXES:
            src = '%s "%s/lib/x.inc.sh"\n' % (kw, pre)
            case('the %r keyword with the %s prefix is a source line' % (kw, pre),
                 resolves_to(src, 'lib/x.inc.sh') == [1], (src, iter_sources(src)))
    # THE TWO FORMS THAT WERE INVISIBLE: an env prefix before the keyword, and a source line carrying arguments. Both are
    # correct shell and both resolve to the library; a reader that misses them reports a file that sources a lib as never
    # sourcing it, which is the false red this resolver exists to end.
    # THE COMPARISON SITS ON ONE LINE IN EACH OF THESE, and that is not cosmetic: the per-case operator flips a compare
    # node and reports the line it starts on, so a comparison written across two lines is a flip the operator cannot
    # confirm landed - it reported this very case as a no-op and the subject as unmeasured.
    env_prefixed = resolves_to('R12_HELPERS_ONLY=1 source "$(dirname "$0")/r12_rows.sh" "$APK" "$ROOT/setup"\n',
                               'r12_rows.sh')
    case('an env-prefixed source line is a source line', env_prefixed == [1], env_prefixed)
    with_args = resolves_to('. "$HERE/pty_rows.sh" placeholder-apk "$OUT"\n', 'pty_rows.sh')
    case('a source line with arguments resolves to its path and ignores the arguments', with_args == [1], with_args)
    first = _first_word('"$(dirname "$0")/r12_rows.sh" "$APK"')
    case('the path is a word, not a run of non-space characters', first == '"$(dirname "$0")/r12_rows.sh"', first)

    # A BARE PATH AND A COMMENT AFTER IT are both ordinary in this tree.
    case('an unquoted path with a trailing comment resolves',
         resolves_to('source $HERE/lib/x.inc.sh   # the helper\n', 'lib/x.inc.sh') == [1])
    # AND IT CANNOT GREEN WHAT IT SHOULD RED. A different library, a commented-out source line, an assignment whose name
    # begins with the keyword, and a line that is not a source line at all are four ways to be wrong in the other direction.
    case('a different library is not the one asked for',
         resolves_to('. "$HERE/lib/other.inc.sh"\n', 'lib/x.inc.sh') == [])
    case('a commented-out source line is not a source line',
         resolves_to('# . "$HERE/lib/x.inc.sh"\n', 'lib/x.inc.sh') == [])
    case('an assignment beginning with the keyword is not a source line',
         resolves_to('sourced=1\nsource_dir=$HERE/lib\n', 'lib/x.inc.sh') == [])
    case('a plain command is not a source line',
         resolves_to('bash "$HERE/lib/x.inc.sh"\n', 'lib/x.inc.sh') == [])
    # THE LINE NUMBER IS PART OF THE ANSWER, because a red that cannot say which line is a red a reader has to hunt for.
    case('the line number is the line the source line is on',
         resolves_to('set -u\nHERE=$(pwd)\n. "$HERE/lib/x.inc.sh"\n', 'lib/x.inc.sh') == [3])
    print('lib_src_lines self-test: %d case(s) wrong' % fails)
    return 0 if fails == 0 else 1


if __name__ == '__main__':
    import sys
    sys.exit(self_test() if '--self-test' in sys.argv else self_test())
