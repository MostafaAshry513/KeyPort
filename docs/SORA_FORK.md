# Sora fork and real code folding (plan)

Status: plan only. No Sora code is vendored yet.

## Why fork
KeyPort uses Sora 0.24.4 (pinned). Sora has no folding API: its `Layout` maps rows to lines 1:1 (or by wrap), and nothing can hide a line range. The user decided KeyPort should own its editor, so we vendor Sora and extend it.

## License (must be handled first)
Sora is LGPL-2.1. KeyPort is MIT. Vendoring and modifying Sora is allowed, but:
- the modified Sora sources must stay under LGPL-2.1 (keep the LICENSE file and copyright headers in the vendored module);
- KeyPort app code stays MIT and talks to the module through its public API only;
- THIRD_PARTY.md must list the fork, the upstream tag (0.24.4), and that it is modified;
- the APK is a debug/open-source build with all sources public, which satisfies the relink/replace requirement.

## Layout of the fork
Vendor `editor/` of tag 0.24.4 as Gradle module `:sora-editor` (package names unchanged, so no app code changes), drop upstream modules we do not use. Record every local change in `sora-editor/KEYPORT_CHANGES.md`. Keep the Chaquopy/Kotlin pins untouched.

## Fold design
The seam is `widget/layout/Layout` (getLineNumberForRow, getRowAt, getRowCount, getRowIndexForPosition, getCharPositionForLayoutOffset, getUp/DownPosition, getCharLayoutOffset, getRowCountForLine, obtainRowIterator).
- `FoldingLayout` wraps the existing LineBreakLayout/WordwrapLayout and a sorted set of folded ranges (start line stays visible, lines start+1..end hidden).
- Row <-> line mapping uses prefix arrays rebuilt when folds or text change; edits inside or across a fold unfold it.
- Cursor math: any selection or caret movement that lands in a hidden line moves to the fold start; Up/Down skip hidden lines; select-all, copy and search operate on real text (hidden text is included).
- Renderer: fold start row shows a "..." marker and the line number gutter shows a fold arrow; line numbers stay the real ones.
- Commands: Ctrl+Shift+[ fold block at caret, Ctrl+Shift+] unfold, palette Fold All / Unfold All. Ranges come from FoldRanges (indent/brace based, already in the app).
- Persistence: folds are not persisted across kill (same as caret on hot exit).

## QA rows to write BEFORE landing the feature
1. Fold a method, caret above it, Down arrow goes to the line after the block, never into it.
2. Caret inside a block, fold it: caret moves to the fold start line.
3. Type at the end of the fold start line: the fold stays; edit inside hidden text via Replace-all: the fold opens.
4. Select-all then copy: clipboard has the hidden lines too.
5. Search a word that only occurs in hidden text: the fold opens at the match.
6. Go to line N inside a fold: fold opens.
7. Word wrap on and off, with a fold, scroll to the end: no blank gap, no overlap.
8. Rotate while folded: layout correct, line numbers real.
9. Undo/redo across a fold: no crash, fold state consistent.
10. Multi-cursor (Ctrl+D) with a fold between carets: no caret ends in a hidden line.
11. Split view (Ctrl+\): folds are per pane.
12. Tap on the fold marker unfolds; tap in the gutter arrow toggles.
