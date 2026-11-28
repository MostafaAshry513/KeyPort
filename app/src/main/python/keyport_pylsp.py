"""Starts python-lsp-server (pylsp) as a TCP server on localhost. Blocks forever; run in a thread.

Owner side (Kotlin):  Python.getInstance().getModule("keyport_pylsp").callAttr("serve", port)
Requires `install("python-lsp-server")` in the chaquopy pip block (build file, owned by someone else).
"""


def serve(port, host="127.0.0.1"):
    from pylsp.python_lsp import start_tcp_lang_server, PythonLSPServer

    start_tcp_lang_server(host, int(port), False, PythonLSPServer)
