#!/bin/sh
set -eu
dest="${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/.env"
mkdir -p "$(dirname "$dest")"
# Truncate first so an incremental build can never retain an older credential.
: > "$dest"
[ "${CONFIGURATION:-}" = Debug ] && [ "${EASYSTEP_EMBED_KEY:-YES}" = YES ] || exit 0
[ -f "$SRCROOT/.env" ] || exit 0
if [ "$PLATFORM_NAME" = iphonesimulator ]; then
    printf 'QWEN_DEVELOPMENT_FILE=%s\n' "$SRCROOT/.env" > "$dest"
elif [ "$PLATFORM_NAME" = iphoneos ]; then
    /usr/bin/python3 "$SRCROOT/scripts/qwen-device-token.py" "$SRCROOT/.env" "$dest"
fi
