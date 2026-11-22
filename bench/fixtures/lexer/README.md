# Locked native lexer corpus

Eight inputs mix real Yuku source text with controlled JS, Unicode, literal and JSX workloads. `manifest.json` fixes byte hashes and explicit lexical-goal offsets; `tools/generate_lexer_corpus.mbtx --check` verifies the raw bytes and generated inputs. Upstream files are unmodified MIT test data with `LICENSE.yuku`, from commit `f215d1f25322751162ec46219dfde5c7314396c4`.

The JS files under the upstream npm directory are scanned as source bytes only. No JavaScript is executed and no Node/NAPI package or boundary is part of the product or timer. The real JS and TS files contain actual project code/declarations; controlled repeated blocks exercise token densities and modes without claiming a representative project distribution. Grammar, type checking, binding validity, and regexp pattern semantics are separate later phases.

The native fixture loader validates raw UTF-8 and consumes every declared goal offset before timing. The timed scanner validates all consumed bytes again; there is no hidden “already validated” optimization. Source reads, fixture setup, supplied goal-plan construction and process startup are outside core scan time, with their boundaries declared in each report.
