# Third-party parts of Local Agent IME

The app's own code is MIT licensed. It ships with these, unmodified except where noted:

| Part | What for | License |
| --- | --- | --- |
| [X-ASR-zh-en](https://github.com/Gilgamesh-J/X-ASR) speech model, in the 8-bit ONNX form [published by sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx/releases/tag/asr-models) (2026-06-03). Files renamed, and its word list also written out as text | Recognizing English, Mandarin and both mixed | [Apache 2.0](Apache-2.0.txt) |
| [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) 2.0.4, with kaldi-native-fbank, kaldi-decoder, kaldifst, OpenFst and SentencePiece | Running the model | [Apache 2.0](Apache-2.0.txt) |
| [ONNX Runtime](https://github.com/microsoft/onnxruntime) 1.28.2, Copyright (c) Microsoft Corporation | Running the model | MIT, see `onnxruntime-LICENSE` and `onnxruntime-ThirdPartyNotices.txt` in the app |
| [utf8proc](https://github.com/JuliaStrings/utf8proc) | Part of sherpa-onnx | [MIT](utf8proc.txt) |
| [KISS FFT](https://github.com/mborgerding/kissfft) | Part of sherpa-onnx | [BSD 3-Clause](kissfft.txt) |

## Where the speech model comes from

- **Authors**: the X-ASR project. [Source](https://github.com/Gilgamesh-J/X-ASR), [model card](https://huggingface.co/GilgameshWind/X-ASR-zh-en), [license](https://github.com/Gilgamesh-J/X-ASR/blob/838297cd47fed858e6cf72eaf5a52f948a3edd73/LICENSE).
- **Conversion**: not made by the authors. The sherpa-onnx project (k2-fsa, maintainer csukuangfj) converted the authors' punctuation checkpoint to 8-bit ONNX with [this script](https://github.com/k2-fsa/sherpa-onnx/blob/4d40f91e0ddedf4bc7937aee5a2ca5862785a745/scripts/zipformer-transducer/x-asr/export-non-streaming.sh). Local Agent IME downloads that result.
- **Download**: <https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-x-asr-zipformer-transducer-zh-en-punct-int8-2026-06-03.tar.bz2>

| File | SHA-256 |
| --- | --- |
| the download, tar.bz2 | `5d02c36d7b44e886b7c8f0d8e051f8713acab96c264bb6ef9e718be39a6a2224` |
| encoder.onnx, was encoder-epoch-99-avg-1.int8.onnx | `7f6aa62056efd8af9da13e0faa81cd3f284d2fb2e3b63de56fd2dfd3450910dc` |
| decoder.onnx, was decoder-epoch-99-avg-1.onnx | `72f47405d3c1033bebccbef82f90071e7b4ba3e71b9c986f2b74244b25723aed` |
| joiner.onnx, was joiner-epoch-99-avg-1.int8.onnx | `aedb7fa697b2ab43f20499826fff7c997eea7d67db77be97769aeeeb726e63b3` |
| tokens.txt | `b818a60878b9aae978cbb8ad594acbd403d76d1af2e31ef4197c84e2dbdba27c` |

`bpe.vocab` is written by `fetch.sh` from `bpe.model` in the same download.

## Where sherpa-onnx comes from

- **Version**: 2.0.4, commit `4d40f91e0ddedf4bc7937aee5a2ca5862785a745`. [License](https://github.com/k2-fsa/sherpa-onnx/blob/4d40f91e0ddedf4bc7937aee5a2ca5862785a745/LICENSE).
- **Download**, built by the project itself: <https://github.com/k2-fsa/sherpa-onnx/releases/download/v2.0.4/sherpa-onnx-v2.0.4-osx-arm64-static-no-tts-lib.tar.bz2>, SHA-256 `c59422852f4af8d8efbc797785b9e0c0b09c973b2fc01020b375f33b08e71d2c`

Neither project has an Apache NOTICE file, as of December 2026. The X-ASR repository only carries ONNX Runtime's own notices, for a separate app of theirs.

In the app these files are in `Contents/Resources/Licenses`.
