# Yuku token reference snapshots

Files in this directory are unmodified test data and the MIT notice from Yuku 0.28.1, commit `f215d1f25322751162ec46219dfde5c7314396c4`; `lock.json` records exact source paths and SHA256. They are not built or executed by moonbit-ts.

`src/internal/lexcheck/fixtures.mbt` adapts selected independently specified token snapshots to native byte coordinates and explicit lexical goals. Our scanner retains EOF once; the Yuku JavaScript token view excludes it. UTF-16 offsets produced by Yuku's JavaScript wrapper do not replace native byte spans. Generic closing-angle splitting is a parser operation in P3, and JavaScript strings containing raw lone surrogates are outside the native UTF-8 source contract; escaped UTF-16 surrogates are covered by native string / template values.

The other fixed cases specify ECMA-262 2025 / JSX lexical productions and moonbit-ts recovery spans. Invalid grammar and semantic cases remain lexically accepted where appropriate. This is a fixed-reference oracle, with no claim of a dynamic full Yuku / TypeScript differential run.

Verify the vendored bytes without the original checkout:

```powershell
moon run --release --target native --deny-warn tools/lock_lexer_fixtures.mbtx --check
```
