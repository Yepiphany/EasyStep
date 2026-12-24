#!/bin/sh
# Optional one-time setup for simulator runtimes missing Chinese dictation.
set -eu
cd "$(dirname "$0")/../SimulatorSpeech"
mkdir -p .cache

fetch() {
    file=".cache/$1"
    if [ ! -f "$file" ] || ! echo "$2  $file" | shasum -a 256 -c - >/dev/null 2>&1; then
        curl --fail --location --retry 3 --continue-at - --output "$file.part" "$3"
        echo "$2  $file.part" | shasum -a 256 -c - || {
            rm -f "$file.part"
            exit 1
        }
        mv "$file.part" "$file"
    fi
}

archive=whisper-v1.8.3-xcframework.zip
model=ggml-base-q5_1.bin
fetch "$archive" a970006f256c8e689bc79e73f7fa7ddb8c1ed2703ad43ee48eb545b5bb6de6af \
    "https://github.com/ggml-org/whisper.cpp/releases/download/v1.8.3/$archive"
fetch "$model" 422f1ae452ade6f30a004d7e5c6a43195e4433bc370bf23fac9cc591f01a8898 \
    "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/$model"
slice=build-apple/whisper.xcframework/ios-arm64_x86_64-simulator
unzip -qo ".cache/$archive" "$slice/whisper.framework/*" -d .cache
cp ".cache/$model" "$model"
ditto ".cache/$slice/whisper.framework" whisper.framework
# The upstream module map names other libraries, disabling implicit self-linking.
sed -i '' '/link framework "Accelerate"/i\
    link framework "whisper"
' whisper.framework/Modules/module.modulemap
echo "Simulator speech ready. Clean the EasyStep build folder before rebuilding."
