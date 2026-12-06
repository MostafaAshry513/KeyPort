#!/usr/bin/env bash
# qa_touch.sh at portrait 1080x2400. Usage: qa_touch_port.sh apk outdir
export QA_GEOM=1080x2400
exec bash "$(dirname "$0")/qa_touch.sh" "$@"
