#!/bin/sh
set -eu
# Do not source the file, print values or copy unrelated credentials.
dest="${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/.env"
mkdir -p "$(dirname "$dest")"
if [ "${EASYSTEP_EMBED_KEY:-YES}" = YES ] && [ -f "$SRCROOT/.env" ]; then
    /usr/bin/awk '/^[ \t]*(export[ \t]+)?TONGJI_API_KEY[ \t]*=/ {sub(/^[ \t]*(export[ \t]+)?TONGJI_API_KEY[ \t]*=/,"TONGJI_API_KEY="); print; exit}' "$SRCROOT/.env" > "$dest"
else
    : > "$dest"
fi
