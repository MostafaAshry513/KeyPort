package app.keyport.ide

private var n=0
private fun finding(id:String,ok:Boolean,msg:String){ println((if(ok)"ok     " else "BREAK  ")+id+(if(ok)"" else ": $msg")); if(!ok) n++ }
private fun p(l:Int,c:Int)=LspPosition(l,c)
private fun r(a:Int,b:Int,c:Int,d:Int)=LspRange(p(a,b),p(c,d))
fun main(){
  // A same-position inserts keep array order (LSP spec)
  val a=LspFeatures.applyEdits("x", listOf(LspTextEdit(r(0,0,0,0),"A"),LspTextEdit(r(0,0,0,0),"B")))
  finding("A same-pos inserts in array order", a=="ABx", "got '$a', expected 'ABx'")
  val a2=LspFeatures.applyEdits("ab", listOf(LspTextEdit(r(0,1,0,1),"1"),LspTextEdit(r(0,1,0,2),"Z")))
  finding("A2 insert then replace at same start", a2=="a1Z", "got '$a2'")
  // B both changes and documentChanges
  val we=LspFeatures.parseWorkspaceEdit(mapOf(
    "changes" to mapOf("file:///a.py" to listOf(mapOf("range" to mapOf("start" to mapOf("line" to 0,"character" to 0),"end" to mapOf("line" to 0,"character" to 1)),"newText" to "Z"))),
    "documentChanges" to listOf(mapOf("textDocument" to mapOf("uri" to "file:///a.py","version" to 3),"edits" to listOf(mapOf("range" to mapOf("start" to mapOf("line" to 0,"character" to 0),"end" to mapOf("line" to 0,"character" to 1)),"newText" to "Z"))))))!!
  finding("B changes+documentChanges not doubled", we.changes["file:///a.py"]!!.size==1, "edits=${we.changes["file:///a.py"]!!.size} (same edit applied twice corrupts text)")
  // C resource operations
  val rc=LspFeatures.parseWorkspaceEdit(mapOf("documentChanges" to listOf(mapOf("kind" to "rename","oldUri" to "file:///a.py","newUri" to "file:///b.py"))))!!
  finding("C resource op (file rename) is surfaced (adapted: rc.unsupported flag, per instruction)", rc.unsupported.isNotEmpty() && rc.changes.isEmpty(), "WorkspaceEdit has no edits and no signal that a file rename was dropped; plan thinks rename succeeded with 0 edits")
  // D snippet strip
  val cases=mapOf("print(\${1})\$0" to "print()", "f(\${1:a}, \${2:b})\$0" to "f(a, b)", "\${0}x" to "x", "a\\\$5" to "a\$5",
     "\${1:a\\}b}" to "a}b", "\$TM_FILENAME" to "", "x\${1|p,q|}" to "xp", "\${1:\${2:in}ner}" to "inner")
  for((i,e) in cases) { val g=LspFeatures.stripSnippet(i); finding("D stripSnippet(${i.replace("\\","\\\\")})", g==e, "got '$g', expected '$e'") }
  // E deep JSON on small stack
  var res="no error"
  val t=Thread(null,{ try{ LspJson.parse("[".repeat(100000)+"]".repeat(100000)) }catch(e:Throwable){ res=e.javaClass.simpleName } },"x",512*1024); t.start(); t.join()
  finding("E deeply nested JSON -> Exception (readLoop catches only Exception)", res=="no error"||res.endsWith("Exception"), "throws $res which readLoop's catch(Exception) does not catch: reader thread dies, app process crashes on Android")
  // F malformed JSON exception types
  for(s in listOf("[","{","\"\\","\"\\u12","[1,","{\"a\"","-","tru")){ val ex=try{LspJson.parse(s);"none"}catch(e:Throwable){e.javaClass.simpleName}; finding("F parse(${s.replace("\\","\\\\")}) -> IllegalArgumentException", ex=="IllegalArgumentException", ex) }
  // G CRLF / lone CR
  val g1=LspClient.applyChange("ab\r\ncd", TextChange(0,99,0,99,"X"))
  finding("G insert past EOL on CRLF line lands before \\r", g1=="abX\r\ncd", "got ${g1.replace("\r","\\r").replace("\n","\\n")}")
  val g2=LspClient.applyChange("ab\rcd", TextChange(1,0,1,1,"X"))
  finding("G lone-CR doc: line 1 is 'cd'", g2=="ab\rXd", "got ${g2.replace("\r","\\r")}")
  // H astral/emoji columns
  val h=LspClient.applyChange("\uD83D\uDE00ab", TextChange(0,2,0,3,"X"))
  finding("H UTF-16 columns with emoji", h=="\uD83D\uDE00Xb", "got $h")
  // I popup edges
  val pi=LspFeatures.popup(listOf(CompletionItem("foobar",6,null,null,"foobar",false,null,null,null,null)),"fo",0,5)
  finding("I popup col beyond line: replace end clamped", pi.firstOrNull()?.replace?.end?.character==2, "replace=${pi.firstOrNull()?.replace}")
  val pa=LspFeatures.popup(listOf(CompletionItem("\u0645\u0631\u062D\u0628\u0627",6,null,null,"\u0645\u0631\u062D\u0628\u0627",false,null,null,null,null)),"\u0645\u0631",0,2)
  finding("I popup Arabic prefix matches", pa.size==1, "size=${pa.size}")
  println("breaks: $n"); System.exit(0)
}
