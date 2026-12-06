#!/usr/bin/env bash
# qa_touch.sh at landscape 2400x1080 (his main use). Usage: qa_touch_land.sh apk outdir
export QA_GEOM=2400x1080
exec bash "$(dirname "$0")/qa_touch.sh" "$@"
