#!/bin/sh
set -eu
[ "$PLATFORM_NAME" = iphonesimulator ] || exit 0

source="$SRCROOT/SimulatorSpeech"
resources="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH"
frameworks="$TARGET_BUILD_DIR/$FRAMEWORKS_FOLDER_PATH"
model=ggml-base-q5_1.bin
if [ ! -d "$source/whisper.framework" ]; then
    rm -rf "$frameworks/whisper.framework"
    rm -f "$resources/$model" "$resources/SimulatorSpeechNotices.txt"
    exit 0
fi
mkdir -p "$frameworks"
ditto "$source/whisper.framework" "$frameworks/whisper.framework"
if [ "$CODE_SIGNING_ALLOWED" = YES ]; then
    codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" "$frameworks/whisper.framework"
fi
cp "$source/$model" "$resources/$model"
cp "$source/Notices.txt" "$resources/SimulatorSpeechNotices.txt"
