#!/usr/bin/env python3
"""Read the root-switch notice out of a uiautomator dump: one verdict word, and nothing else.

WHY IT IS A FILE AND NOT A HEREDOC. The reader was inline in term_newroot_explicit.sh, so the only way to know what it did
with an empty dump was to run a device. It has four verdicts plus one it was missing - a dump that parsed but held no node
at all printed sentence-missing, a PRODUCT red on a dump that measured nothing (QA, review of run 49135269894's row).

IT NEVER PARSES THE XML, AND ITS REGEX IS THE QUOTE-AWARE ONE. It matches nodes out of the text with the same pattern
lib/text_attrs.inc.sh carries - `<node(?:[^>"']|"[^"]*"|'[^']*')*>` - so a dump with a malformed prologue, a stray attribute
or a truncated tail still yields whatever nodes are there, and a parse error cannot be mistaken for a verdict. The plain
`<node [^>]*>` this file used stopped at the first '>', INCLUDING ONE INSIDE AN ATTRIBUTE VALUE: the notice sentence carries
no '>', but a dump's neighbours do, and a node whose text held one came back truncated and read as carrying nothing.
That is safe for this row in both directions: it cannot fail to read a dump that holds the notice, and a dump it cannot read
at all falls to no-nodes and NO-SIGNAL rather than to a red.

VERDICTS
  no-nodes          the dump holds no <node> element. NO-SIGNAL, never a red: nothing was read.
  sentence-missing  nodes were read and none carries the sentence this feature is about.
  chord-missing     the sentence is there and no node carries 'Ctrl+Shift'.
  different-nodes   both are on screen and not in the same node, so nothing says they are one notice.
  names-a-path:P    the node carrying the sentence also names a path for the running shell.
  ok                one node carries the sentence and the chord, and names no path for the running shell.
"""
import re
import sys

SENTENCE = 'Terminals keep the folder they started in'
CHORD = 'Ctrl+Shift'
OLD_ROOTS = ('/sdcard/Documents/KpFlow', '/storage/emulated/0/Documents/KpFlow')


def _attrs(node, name):
    m = re.search(name + r'="([^"]*)"', node)
    return m.group(1) if m else ''


def old_root(text):
    """The fixture path the node names, when it names one for the running shell, else None.

    THE BOUNDARY IS A PATH COMPONENT, NOT A SLASH, and the rule this replaces had both answers backwards. It asked
    whether the character after the root was a slash: a path that CONTINUED past the root
    (/sdcard/Documents/KpFlow/project) was not flagged, and a token that merely started with the root
    (/sdcard/Documents/KpFlowx) was. The first is inside the old root - the very thing the row says the app cannot check
    - and the second is a different folder that merely shares a prefix. So a match ends at a path component boundary:
    what follows must not continue the name (a letter, digit, '_', '-' or '.'), and a slash after it means a path INSIDE
    the old root and counts.
    """
    for p in OLD_ROOTS:
        i = text.find(p)
        while i >= 0:
            j = i + len(p)
            if j >= len(text) or not (text[j].isalnum() or text[j] in '_-.'):
                return p
            i = text.find(p, j)
    return None


# THE SAME PATTERN THE SHELL LIBRARY CARRIES, in the one place this file matches nodes. A node attribute can hold a '>'
# - a shell redirect in a terminal's text is ordinary - and the plain `<node [^>]*>` stops there, so that node arrives
# truncated and its text is lost. Quote-aware matching is what keeps the attribute whole.
NODE = r'''<node(?:[^>"']|"[^"]*"|'[^']*')*>'''


def verdict(xml):
    nodes = [m.group(0) for m in re.finditer(NODE, xml)]
    if not nodes:
        return 'no-nodes'
    texts = [t for t in [_attrs(n, 'text') for n in nodes] + [_attrs(n, 'content-desc') for n in nodes] if t]
    sent = [t for t in texts if SENTENCE in t]
    both = [t for t in sent if CHORD in t]
    if not sent:
        return 'sentence-missing'
    if not [t for t in texts if CHORD in t]:
        return 'chord-missing'
    if not both:
        return 'different-nodes'
    path = old_root(both[0])
    return 'names-a-path:' + path if path else 'ok'


def self_test():
    bad = 0

    def case(name, cond, detail=None):
        nonlocal bad
        if not cond:
            bad += 1
            print('  FAIL  %s   %s' % (name, detail if detail is not None else ''))
        else:
            print('  PASS  %s' % name)

    empty = '<?xml version="1.0"?><hierarchy rotation="0"></hierarchy>'
    case('a dump with no node at all is no-nodes, not a product red', verdict(empty) == 'no-nodes', verdict(empty))
    case('a well-formed dump with a node and no sentence is sentence-missing',
         verdict('<hierarchy><node text="Hello"/></hierarchy>') == 'sentence-missing')
    case('the sentence without the chord is chord-missing',
         verdict('<hierarchy><node text="%s"/></hierarchy>' % SENTENCE) == 'chord-missing')
    case('sentence and chord in different nodes is different-nodes',
         verdict('<hierarchy><node text="%s"/><node text="Ctrl+Shift+T"/></hierarchy>' % SENTENCE) == 'different-nodes')
    case('one node carrying both is ok',
         verdict('<hierarchy><node text="%s, press Ctrl+Shift+T"/></hierarchy>' % SENTENCE) == 'ok')
    case('the old root named as a whole path is names-a-path',
         verdict('<hierarchy><node text="%s, Ctrl+Shift+T, /sdcard/Documents/KpFlow"/></hierarchy>' % SENTENCE)
         == 'names-a-path:/sdcard/Documents/KpFlow')
    # THE BOUNDARY WAS WIDENED ON 2026-12-14, AND THESE THREE CASES ARE THE WIDENING. The shipped rule flagged a token
    # that only started with the root and left a path inside it alone, which is the pair of answers the row cannot live
    # with: the row's sentence is about a path for the running shell, and /sdcard/Documents/KpFlow/project is one while
    # /sdcard/Documents/KpFlowx is not. Re-read against the certified TERM-EXPLICIT dump of run 49155431960 before the
    # change landed: that notice reads "...opens a new one in /sub" and names no KpFlow path at all, so the certified
    # verdict is ok under both rules and nothing certified moves (CERTIFICATE.md, entry 6).
    case('a path INSIDE the old root is flagged - the boundary is a path component, not a slash',
         verdict('<hierarchy><node text="%s Ctrl+Shift+T /sdcard/Documents/KpFlow/project"/></hierarchy>' % SENTENCE)
         == 'names-a-path:/sdcard/Documents/KpFlow')
    case('a sibling whose name only starts with the old root is not the old root',
         verdict('<hierarchy><node text="%s Ctrl+Shift+T /sdcard/Documents/KpFlowx"/></hierarchy>' % SENTENCE) == 'ok')
    case('nor is a sibling that continues the name with a dot',
         verdict('<hierarchy><node text="%s Ctrl+Shift+T /sdcard/Documents/KpFlow.bak"/></hierarchy>' % SENTENCE) == 'ok')
    case('content-desc carries the sentence as text does',
         verdict('<hierarchy><node content-desc="%s Ctrl+Shift+T"/></hierarchy>' % SENTENCE) == 'ok')
    print('notice_verdict self-test: %d case(s) wrong' % bad)
    return 1 if bad else 0


def main(argv):
    if '--self-test' in argv:
        return self_test()
    if len(argv) != 1:
        print('usage: notice_verdict.py DUMP.xml | --self-test', file=sys.stderr)
        return 2
    print(verdict(open(argv[0], errors='ignore').read()))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
