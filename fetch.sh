#!/bin/sh
# Downloads the speech model and the library that runs it into vendor/, which is not in git.
# build.sh calls this when vendor/ is missing. Every download is pinned by checksum, and an interrupted one resumes.
set -e
cd "$(dirname "$0")"
mkdir -p vendor/download
cd vendor
get() {   # file, checksum, url
    [ "$(shasum -a 256 "download/$1" 2>/dev/null | cut -d' ' -f1)" = "$2" ] && return
    curl -fL --progress-bar --retry 5 -C - -o "download/$1" "$3"
    [ "$(shasum -a 256 "download/$1" | cut -d' ' -f1)" = "$2" ] || { echo "Checksum mismatch: vendor/download/$1. Delete it and try again." >&2; exit 1; }
}
raw=https://raw.githubusercontent.com
sherpa=https://github.com/k2-fsa/sherpa-onnx/releases/download
model=sherpa-onnx-x-asr-zipformer-transducer-zh-en-punct-int8-2026-06-03
lib=sherpa-onnx-v2.0.4-osx-arm64-static-no-tts-lib
get model.tar.bz2 5d02c36d7b44e886b7c8f0d8e051f8713acab96c264bb6ef9e718be39a6a2224 "$sherpa/asr-models/$model.tar.bz2"
get lib.tar.bz2 c59422852f4af8d8efbc797785b9e0c0b09c973b2fc01020b375f33b08e71d2c "$sherpa/v2.0.4/$lib.tar.bz2"
get c-api.h 584fab7e0a2e5efc2655fcf181f5949bf2fb506fbec0994c042cdf57b3ed277b "$raw/k2-fsa/sherpa-onnx/v2.0.4/sherpa-onnx/c-api/c-api.h"
get onnxruntime-LICENSE 2f07c72751aed99790b8a4869cf2311df85a860b22ded05fa22803587a48922c "$raw/microsoft/onnxruntime/v1.28.2/LICENSE"
get onnxruntime-ThirdPartyNotices.txt 0e07b95f3a8d6230037707c5c4a2b554d12c4cb67369669ac255635528ffcee2 "$raw/microsoft/onnxruntime/v1.28.2/ThirdPartyNotices.txt"

rm -rf model include lib licenses
mkdir -p model include licenses
tar xjf download/model.tar.bz2
for part in encoder decoder joiner; do mv "$model/$part"-*.onnx "model/$part.onnx"; done
mv "$model/tokens.txt" model/
# The library wants the word pieces as text, the model ships them as a SentencePiece protobuf:
# field 1, repeated, is a piece, holding its text (field 1) and its score (field 2, a float).
/usr/bin/python3 - "$model/bpe.model" model/bpe.vocab <<'PYTHON'
import struct, sys
data, at, lines = open(sys.argv[1], "rb").read(), 0, []
def number():
    global at
    value = shift = 0
    while True:
        byte = data[at]; at += 1
        value |= (byte & 127) << shift; shift += 7
        if byte < 128: return value
while at < len(data) and data[at] == 0x0A:
    at += 1; end = number(); end += at
    text, score = "", 0.0
    while at < end:
        tag = data[at]; at += 1
        if tag == 0x0A: size = number(); text = data[at:at + size].decode(); at += size
        elif tag == 0x15: score = struct.unpack("<f", data[at:at + 4])[0]; at += 4
        else: number()
    lines.append(f"{text}\t{score}\n")
open(sys.argv[2], "w").writelines(lines)
PYTHON
rm -rf "$model"
tar xjf download/lib.tar.bz2
mv "$lib/lib" lib
rm -rf "$lib"
cp download/c-api.h include/
printf 'module SherpaOnnx {\n    header "c-api.h"\n    export *\n}\n' > include/module.modulemap
cp download/onnxruntime-* licenses/
touch complete
