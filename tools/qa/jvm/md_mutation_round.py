#!/usr/bin/env python3
"""md_mutation_round.py - one mutation, one behaviour, and the markdown cases it reds.

WHAT IT DOES. Applies a single edit to the code under test in a scratch copy (the tree is never modified), compiles the
pure-JVM markdown sources and tests, runs them with JUnit, and writes the failing case names to
/tmp/mdmut-<mutation>.txt. tools/qa/MD_MUTATION_INVENTORY.md is the record of the rounds and is updated from those files.

WHAT IT DOES NOT DO, and why the inventory says so rather than counting greens:
  - it only compiles the classes that do not import android or org.eclipse, so MdCodeTokenizerTest (tm4e) is out of
    reach here and is asked by the Gradle build or not at all;
  - it runs JUnit classes only, so the older object-main suites (MarkdownRendererTest, MdPreviewTest, MarkdownFenceTest,
    MarkdownMemoDiffTest) are skipped and are listed as not asked;
  - a mutation that does not target a class's behaviour tells you nothing about that class either way. A low red count on
    an asked class means the wrong question was asked, not that the tests are weak.

USAGE
    python3 tools/qa/jvm/md_mutation_round.py <mutation>     # one of MUTS below
    python3 tools/qa/jvm/md_mutation_round.py --list
"""
import subprocess, sys, os
D='app/src/main/kotlin/app/keyport/ide'; T='app/src/test/kotlin/app/keyport/ide'
K='/workspace/kotlinc/kotlinc/bin/kotlinc'; STD='/workspace/kotlinc/kotlinc/lib/kotlin-stdlib.jar'; J='/tmp/kt2/junit.jar:/tmp/kt2/hamcrest.jar'
MUTS={
 'tokenizeonce':('MdPreview: the block is tokenized twice instead of once','MdPreview.kt',
   '                val blockSpans = tokenize(b.language, b.code)','                val blockSpans = tokenize(b.language, b.code).also { tokenize(b.language, b.code) }'),
 'remoteimages':('MdRemoteImages.sampleFor: the sample never follows the smaller side','MdRemoteImages.kt',
   '    fun sampleFor(width: Int, height: Int, maxPx: Int = MAX_PX): Int {','    fun sampleFor(width: Int, height: Int, maxPx: Int = MAX_PX): Int {\n        if (true) return 1'),
 'codecopy':('MdCodeCopy.textOf: the block is copied without the slice at the caret','MdCodeCopy.kt',
   '        slicesOf(items, at).joinToString("") { it.code }','        slicesOf(items, at).joinToString("\\n") { it.code }'),
 'imageonly':('MdPreview: a paragraph that holds only a picture is drawn as an empty row above it','MdPreview.kt',
   '            is MdBlock.Paragraph -> {\n                val text = pieces(b.spans)\n                if (text.any { it.text.isNotBlank() } || b.spans.none { it is MdSpan.Image })','            is MdBlock.Paragraph -> {\n                val text = pieces(b.spans)\n                if (true)'),
 'html':('MdHtml.blocks: the export carries no block at all','MdHtml.kt',
   '    fun blocks(list: List<MdBlock>, indent: String = ""): String = buildString {','    fun blocks(list: List<MdBlock>, indent: String = ""): String = buildString { if (true) return ""'),
 'htmlcomment':('MdHtml.blankComments: comments are never blanked, so they reach the preview as text','MdHtml.kt',
   '        if (!text.contains("<!--")) return text','        if (true) return text'),
 'outline':('MdOutline.entries: a heading never becomes an outline entry','MdOutline.kt',
   '        if (item is MdItem.Heading) Entry(i, item.level, text(item.pieces)) else null','        if (item is MdItem.Para) Entry(i, 1, text(item.pieces)) else null'),
 'rename':('MdHeadingRename.rename: a rename changes nothing','MdHeadingRename.kt',
   '    fun rename(source: String, line: Int, newText: String): Result {','    fun rename(source: String, line: Int, newText: String): Result {\n        if (true) return Result(source, false, "mutation", 0)'),
 'checkbox':('MdPreview: a task item is drawn as a bullet whose marker is the state','MdPreview.kt',
   '                if (item.checked != null) {','                if (false) {'),

 'tasktoggle':('MdTaskToggle.toggle: the box is never actually flipped','MdTaskToggle.kt',
   '        if (line < 0) return null','        if (true) return null'),
 'scroll':('MdScrollSync.itemForLine: an item that starts exactly at the caret line no longer matches','MdScrollSync.kt',
   'if (at <= line) found = i else break','if (at < line) found = i else break'),
 'images':('MdImages.resolve: every target is Unsupported','MdImages.kt','        val t = target.trim()\n        if (t.isEmpty()) return MdImageTarget.Unsupported("the target is empty")','        val t = target.trim()\n        if (true) return MdImageTarget.Unsupported("the target is empty")'),
 'frontmatter':('MdFrontMatter.count: front matter is never skipped','MdFrontMatter.kt','        if (all.size < 2) return 0','        if (true) return 0'),
 'find':('MdFind.findAll: the search finds nothing at all','MdFind.kt','    fun findAll(items: List<MdItem>, query: String): List<Hit> {\n        if (query.isEmpty() || query.isBlank()) return emptyList()','    fun findAll(items: List<MdItem>, query: String): List<Hit> {\n        if (true) return emptyList()\n        if (query.isEmpty() || query.isBlank()) return emptyList()'),
 'toc':('MdToc.build: a document with headings still writes no list','MdToc.kt','        if (headings.size < 2) {','        if (true) {'),
 'exportname':('MdExport.htmlName: the markdown extension is kept, so notes.md exports as notes.md.html','MdExport.kt',
   '            dot > 0 -> base.substring(0, dot)','            dot > 0 -> base'),
 'exportquestion':('MdExport.besideQuestion: a document with nothing relative is asked where to save anyway','MdExport.kt',
   '        if (relativeTargets <= 0) return null','        if (relativeTargets < 0) return null'),
 'exportsingular':('MdExport: one relative target is counted in the plural','MdExport.kt',
   '        val what = if (relativeTargets == 1) "1 relative image or link" else "$relativeTargets relative images or links"\n        return "This document has','        val what = if (false) "1 relative image or link" else "$relativeTargets relative images or links"\n        return "This document has'),
 'exportcount':('MdExport.elsewhereNote: the warning counts two targets whatever the document has','MdExport.kt',
   '        return "Saved elsewhere: the $what will not resolve from there"','        return "Saved elsewhere: the 2 relative images or links will not resolve from there"'),
 'slug':('MdAnchors.slug: underscore and hyphen are no longer part of the word','MdPreview.kt',
   "ch == '_' || ch == '-' -> sb.append(ch)","ch == '_' || ch == '-' -> {}"),
}
if len(sys.argv) < 2 or sys.argv[1] == '--list':
    for k,(name,f,old,new) in MUTS.items(): print(f'{k:14} {name}')
    sys.exit(0)
n=sys.argv[1]; name,f,old,new=MUTS[n]
src=open(f'{D}/{f}').read(); assert src.count(old)==1,(n,src.count(old))
os.makedirs(f'/tmp/mdm{n}',exist_ok=True)
open(f'/tmp/mdm{n}/{f}','w').write(src.replace(old,new))
srcs=[]
for x in os.listdir(D):
    if (x.startswith('Md') or x.startswith('Markdown')) and x.endswith('.kt'):
        p=f'{D}/{x}'
        if any(l.startswith('import android') or l.startswith('import org.eclipse') for l in open(p).read().split('\n')[:15]): continue
        srcs.append(f'/tmp/mdm{n}/{x}' if x==f else p)
tests=[f'{T}/{x}' for x in os.listdir(T) if (x.startswith('Md') or x.startswith('Markdown')) and x.endswith('.kt') and '@Test' in open(f'{T}/{x}').read()
       and not any(l.startswith('import android') or l.startswith('import org.eclipse') for l in open(f'{T}/{x}').read().split('\n')[:15])]
os.makedirs(f'/tmp/mdm{n}/cls',exist_ok=True)
r=subprocess.run([K,'-cp',f'{STD}:{J}']+srcs+tests+[f'{T}/mdold/MarkdownRendererPreMemo.kt','-d',f'/tmp/mdm{n}/cls'],capture_output=True,text=True)
errs=[l for l in (r.stdout+r.stderr).split('\n') if 'error:' in l]
if errs: print('COMPILE FAILED',errs[:2]); sys.exit(1)
classes=['app.keyport.ide.'+os.path.basename(t)[:-3] for t in tests]
r=subprocess.run(['java','-cp',f'/tmp/mdm{n}/cls:{STD}:{J}','org.junit.runner.JUnitCore']+classes,capture_output=True,text=True,cwd='app')
print(f'MUTATION {n}: {name}')
fails=[l for l in (r.stdout+r.stderr).split('\n') if ') ' in l and l.strip().startswith(tuple(str(i)+')' for i in range(1,60)))]
open(f'/tmp/mdmut-{n}.txt','w').write('\n'.join(fails))
for l in fails: print('   ', l[:160])
tail=[l for l in (r.stdout+r.stderr).split('\n') if l.startswith('Tests run') or l.startswith('OK')]
print('   ', tail[-1] if tail else 'no summary')
