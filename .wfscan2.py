import json, re
blocks = json.load(open('/tmp/wf_blocks.json'))
# reload effective lines by re-parsing (json lacks eff)
import importlib.util, sys
spec = importlib.util.spec_from_file_location('w', '.wfscan.py')
