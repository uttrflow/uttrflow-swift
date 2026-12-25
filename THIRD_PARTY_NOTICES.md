# Third-party notices

Uttrflow is MIT licensed ([LICENSE](LICENSE)). It links the open-source packages below and
downloads the model weights below. Each package keeps its own licence and copyright; the
full text is in the package's repository at the pinned version.

Versions are those pinned in `Package.resolved`.

## Packages linked into the app

| Package | Version | Licence | Used for | Link |
|---|---|---|---|---|
| WhisperKit (argmax-oss-swift) | 1.1.1 | MIT | on-device speech recognition | https://github.com/argmaxinc/argmax-oss-swift |
| mlx-swift | 0.31.6 | MIT | on-device inference runtime | https://github.com/ml-explore/mlx-swift |
| mlx-swift-lm | 3.31.4 | MIT | on-device language-model loading | https://github.com/ml-explore/mlx-swift-lm |
| swift-transformers | 1.3.4 | Apache-2.0 | tokenizers | https://github.com/huggingface/swift-transformers |
| swift-huggingface | 0.13.0 | Apache-2.0 | model download client | https://github.com/huggingface/swift-huggingface |
| swift-jinja | 2.4.2 | Apache-2.0 | chat templates | https://github.com/huggingface/swift-jinja |
| EventSource | 1.5.1 | MIT | streaming responses | https://github.com/mattt/EventSource |
| yyjson | 0.12.0 | MIT | JSON parsing | https://github.com/ibireme/yyjson |
| Sparkle | 2.9.6 | MIT (bundles BSD-2-Clause and MIT-style components) | signed updates | https://github.com/sparkle-project/Sparkle |
| sentry-cocoa | 9.36.1 | MIT | opt-in crash reports, off by default | https://github.com/getsentry/sentry-cocoa |
| swift-crypto | 4.5.1 | Apache-2.0 | cryptography | https://github.com/apple/swift-crypto |
| swift-asn1 | 1.7.1 | Apache-2.0 | ASN.1 parsing | https://github.com/apple/swift-asn1 |
| swift-collections | 1.6.0 | Apache-2.0 | data structures | https://github.com/apple/swift-collections |
| swift-numerics | 1.1.1 | Apache-2.0 | numerics | https://github.com/apple/swift-numerics |

## Build and development tools only (not in the shipped app)

| Package | Version | Licence | Link |
|---|---|---|---|
| swift-argument-parser | 1.8.2 | Apache-2.0 | https://github.com/apple/swift-argument-parser |
| swift-syntax | 603.0.2 | Apache-2.0 | https://github.com/swiftlang/swift-syntax |

## Bundled data

| Data | Licence | Notice |
|---|---|---|
| CMU Pronouncing Dictionary (derived pronunciation lexicon) | BSD-2-Clause | [Resources/Notices/cmudict-LICENSE.txt](Resources/Notices/cmudict-LICENSE.txt) |
| English BIP-0039 word list | MIT | [Sources/UttrflowCore/Resources/LICENSE-bip39.txt](Sources/UttrflowCore/Resources/LICENSE-bip39.txt) |

Text sources of the technical n-gram table (Swift book, CPython docs, Django docs) are
listed with their licences in [Docs/ngram-sources.md](Docs/ngram-sources.md).

## Model weights (downloaded on first use, not redistributed in this repository)

| Model | Licence | Used for |
|---|---|---|
| Whisper, as Core ML conversions (`argmaxinc/whisperkit-coreml`, tokenizers `openai/whisper-*`) | MIT | speech recognition |
| Gemma 3 4B QAT (`mlx-community/gemma-3-4b-it-qat-4bit`) | Gemma Terms of Use | default clean-up model |
| Gemma 3 1B QAT, Llama 3.2 3B, Qwen3 4B, Ministral 3 3B | Gemma Terms of Use; Llama 3.2 Community Licence; Apache-2.0; Apache-2.0 | alternative candidates, selectable by a hidden setting |

## Compatibility with MIT

- MIT, BSD and Apache-2.0 code can be linked into an MIT project. Apache-2.0 asks that its
  licence text travel with binary copies, so the released app bundle should include this file.
- No GPL, LGPL, AGPL or other copyleft package is linked.
- Gemma and Llama weights are not open-source licences: they carry use restrictions that
  an MIT licence cannot grant. They are downloaded by the user's Mac from the model host,
  never committed or bundled, so the MIT licence of this repository is not affected. Their
  terms still bind anyone who runs them.
