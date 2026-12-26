# Where to start

Five places a first change fits, each small enough for one sitting. Each names the files to open,
the test to write first and the page with the full steps. Run `swift test --filter <Name>` for the
one test case you touch; [CONTRIBUTING.md](../CONTRIBUTING.md) has the rest of the workflow.

## 1. A cleaning pass

Teach the clean-up step one more thing, such as writing out a contraction.

- Read `Sources/UttrflowAI/Passes/ContractionsPass.swift`, the smallest pass in the tree.
- Copy its tests from `Tests/UttrflowAITests/Passes/ContractionsPassTests.swift`, including the
  cases the pass must leave alone.
- Register it once in `Sources/UttrflowAI/Passes/CleaningPipeline+Standard.swift`.
- Steps: [adding-a-pass.md](adding-a-pass.md).

## 2. A corpus case

Add one sentence the clean-up gets wrong. This needs no Swift.

- Pick the category file in `Sources/UttrflowEval/Resources/Corpus/`, for example `everyday.json`.
- Add one JSON object: the words said and the text that should come out.
- Steps and the schema: [adding-a-corpus-case.md](adding-a-corpus-case.md).

## 3. An app that formats like another

Make dictation into one more app follow the rules of its kind, such as a mail client or an editor.

- Add a row to `DestinationRules.standard` in `Sources/UttrflowCore/Models/DestinationRules.swift`.
- Test it in `Tests/UttrflowCoreTests/DestinationFormatterTests.swift`.
- Which change you need, a row or a new destination: [adding-a-destination.md](adding-a-destination.md).

## 4. A credential the clipboard misses

The clipboard masks a copied secret. If one slips through, add the shape.

- Shapes live in `Sources/UttrflowCore/Secrets/`; `SecretShapes.matches(_:)` is the one answer.
- Use an invented example value, never a real key. `make pii-audit` fails on real data.
- Background and what is already covered: [clipboard-secrets.md](clipboard-secrets.md).

## 5. A docs fix

Fix a wrong path, a stale step or a missing link on any page here.

- Open the page for the module you know and check each file it names exists.
- `make docs-audit` finds contradictions between a page and the tree.
- The index of every page: [README.md](README.md).
