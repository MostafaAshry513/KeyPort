#!/usr/bin/env python3
"""Read the root-switch notice out of a uiautomator dump: one verdict word, and nothing else.

WHY IT IS A FILE AND NOT A HEREDOC. The reader was inline in term_newroot_explicit.sh, so the only way to know what it did
with an empty dump was to run a device. It has four verdicts plus one it was missing - a dump that parsed but held no node
at all printed sentence-missing, a PRODUCT red on a dump that measured nothing (QA, review of run 49135269894's row).

IT NEVER PARSES THE XML. It regexes `<node [^>]*>` out of the text, so a dump with a malformed prologue, a stray
attribute or a truncated tail still yields whatever nodes are there, and a parse error cannot be mistaken for a verdict.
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
    """The fixture path the node names, when it names one for the running shell, else None."""
    for p in OLD_ROOTS:
        i = text.find(p)
        while i >= 0:
            j = i + len(p)
            if j >= len(text) or text[j] != '/':
                return p
            i = text.find(p, j)
    return None


def verdict(xml):
    nodes = [m.group(0) for m in re.finditer(r'<node [^>]*>', xml)]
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
    # THE BOUNDARY IS THE SHIPPED ONE, kept rather than quietly widened: a path that CONTINUES past the old root
    # (/sdcard/Documents/KpFlow/project) is not flagged, because the rule returns a root only when the match ends there or
    # is followed by something other than a slash. Widening it would change what a row that already certified asserts, so
    # it is reported as a finding for QA instead of edited here.
    case('a path continuing past the old root is not flagged - the shipped boundary, unchanged',
         verdict('<hierarchy><node text="%s Ctrl+Shift+T /sdcard/Documents/KpFlow/project"/></hierarchy>' % SENTENCE) == 'ok')
    # THE RULE MATCHES THE STRING, NOT A PATH BOUNDARY: a token that merely starts with the old root and continues with
    # a non-slash character is flagged too. Recorded so the next reader knows it is deliberate and shipped, not an
    # oversight in the extraction.
    case('a token that starts with the old root and continues past it without a slash is flagged',
         verdict('<hierarchy><node text="%s Ctrl+Shift+T /sdcard/Documents/KpFlowx"/></hierarchy>' % SENTENCE)
         == 'names-a-path:/sdcard/Documents/KpFlow')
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
