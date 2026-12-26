# Architecture: modules, engines and the two build paths

A map for someone about to read the code. The [README](../README.md) has the build commands;
[Docs/README.md](README.md) has a page per subsystem.

## Building it

Apple Silicon Mac, macOS 26 or later. Xcode 26.6 or later supplies the toolchain; the build
itself is SwiftPM.

```bash
make verify     # lint, PII audit, build, test suite, coverage floor, offline audit
make app        # builds and ad-hoc signs dist/Uttrflow.app
open dist/Uttrflow.app
make help       # every target
```

Optionally, to make the sign-in buttons look like the shipping app:

```bash
./Scripts/fetch-provider-marks.sh
```

That fetches Google's mark from Google. It is not in this repository — it is their
trademark, not ours — and nothing needs it: without it the button carries its wording
alone, exactly as the GitHub button does in every build.

`make app` signs ad-hoc, which is enough to run here and to keep the permission grants
across rebuilds, but Gatekeeper will refuse the bundle on a Mac that did not build it.
**To put a build on another Mac, or to release one, see [`releasing.md`](releasing.md).**
[`packaging.md`](packaging.md) explains why the app is built with `xcodebuild` rather than
`swift build`.

## Quality bar

- 95% line coverage per module, enforced by `Scripts/coverage.sh` and the pre-push gate
- Swift 6 language mode, strict concurrency, warnings as errors
- No force unwraps, no force try, no implicitly unwrapped optionals (lint-enforced)
- A PII audit runs first in `make verify`, so no real name, address or credential can be
  committed by accident

## How the code is arranged

All the deciding lives in Swift Package Manager modules; the app target holds windows,
menu items and SwiftUI views, and no judgement at all. That split is deliberate: it means
`swift test` exercises the entire product headlessly, with no simulator, no UI runner and
no Xcode scheme.

```
Sources/
  UttrflowCore         Shared protocols, models, errors and utilities; imports Foundation, Darwin and os.
  UttrflowAudio        Microphone capture, resampling, WAV encoding, file reading.
  UttrflowSpeech       Speech to text. One engine, two interchangeable recognisers.
  UttrflowAI           Turning a transcript into the words the speaker meant.
  UttrflowContext      What is on screen, so terms and names can be got right.
  UttrflowInput        Getting finished text into whatever the user is typing in.
  UttrflowPipeline     The sequence: listen, transcribe, tidy, insert. And cancelling it.
  UttrflowSettings     What the user chose, kept between launches.
  UttrflowHistory      What was dictated, kept between launches and aged out on a clock.
  UttrflowDictionary   Words you say that a general model does not know, found by sound.
  UttrflowDiagnostics  Opt-in crash and hang reports. The only module that links the crash reporter.
  UttrflowAccount      Who is signed in, and whether the account is still valid.
  UttrflowClipboard    Clipboard history, classification and storage; panel UI lives in Uttrflow/Panel.
  UttrflowPredict      Finishing a line you have typed before: the turn, the gates, the ranking.
  UttrflowPredictStore The corpus of what you have typed, on this Mac, in SQLite.
  UttrflowPredictCapture
                       What may be learned from, and where, and what is refused outright.
  UttrflowUX           What every window and menu should say, decided without drawing it.
  UttrflowPermissions  Reading and requesting what macOS gates the pipeline behind.
  UttrflowEval         Scoring how well it hears and how well it tidies. No model near it.
  UttrflowLocalModel   The AI suggestion model on the GPU, and the clean-up models the bake-off measures.
  UttrflowTestSupport  Fakes and fixtures shared by every test target. Never shipped.
  Uttrflow             The app. Windows and wiring only.
  uttrflow-dev         Developer harness. One command per stage of the pipeline.
  uttrflow-eval        Word error rate and latency, against passages read aloud.
                      Never linked into the app: it can reach the private corpus.
  uttrflow-bakeoff     Scores every clean-up engine against the corpus.
```

Each capability is defined once, as a protocol in `UttrflowCore`, and implemented in
its own module. Nothing above the protocol layer — not the pipeline, not a view —
refers to a concrete engine. [`Docs/`](README.md) has a page per subsystem, from
[insertion](insertion.md) and its traps to [how accuracy is measured](measuring-accuracy.md).

## Trying the pipeline from a terminal

```bash
swift run uttrflow-dev doctor                 # permissions and audio hardware
swift run uttrflow-dev models install         # one-time, 646 MB
swift run uttrflow-dev record -s 5            # record 5s, write a WAV
swift run uttrflow-dev transcribe -s 6        # record and transcribe
swift run uttrflow-dev transcribe voice.wav   # transcribe a file
swift run uttrflow-dev clean "um so i think the the deployment is uh still running"
swift run uttrflow-dev insert "Hello from Uttrflow."   # needs Accessibility access
```

`record` asks for microphone access the first time. Run from a terminal, the permission
belongs to the terminal app rather than to Uttrflow — real first-run behaviour can only
be checked once the app bundle exists.

## Choosing engines

Which implementations run is decided entirely by `EngineConfiguration`:

```swift
EngineConfiguration(
    speech: .whisperKit,
    transformerPreference: [.foundationModels, .localModel, .rules]
)
```

Clean-up engines are tried in order, and the first one that reports itself able to
handle the request wins. An engine that cannot cope with the spoken language steps
aside rather than producing bad output — which is how Hindi is routed away from
Apple's model, whose 23 supported locales do not include it. The preference list must
always end in `.rules`, which can handle anything, so the pipeline can never dead-end.

## Two build paths

`make verify` builds, tests and gates the whole product with `swift build` — that is the
everyday path, and the pre-push hook needs nothing else.

Two things go through `xcodebuild` instead. The app, because of the resource-bundle
problem described in [`packaging.md`](packaging.md). And `UttrflowLocalModel` with `uttrflow-bakeoff`,
because they link MLX, whose Metal shaders SwiftPM's command line cannot compile:

```bash
xcodebuild -downloadComponent MetalToolchain   # once, ~690 MB, only for the bake-off
make bakeoff                                   # scores every clean-up engine
```

MLX is quarantined in that one module and that one executable on purpose, so the everyday
tools, the tests, the pre-push gate — and `make app` — never need the Metal toolchain.

