# Architecture decisions

Each accepted record preserves its original decision; replacement decisions receive a new ID and link their predecessors. A task's actual implementation and acceptance evidence remain in PROGRESS.md and docs/evidence.

| ADR | Decision | Status | Date |
| --- | --- | --- | --- |
| [0001](0001-native-ast-layout.md) | Native AST hot records, cold spans and shared extras | Accepted | 2026-11-21 |
| [0002](0002-cooked-utf16.md) | Owning UTF-16 cooked values and source-local cache | Accepted | 2026-11-21 |
| [0003](0003-native-lexer-policy.md) | Native corpus-based lexer defaults and explicit storage hints | Accepted | 2026-11-21 |
| [0004](0004-native-parser-contract.md) | Shared operator source, compact expression facts and bounded native grammar | Accepted design contract | 2026-11-21 |
| [0005](0005-program-source-goals.md) | One public Lang/SourceType owner and compact checked Program metadata | Accepted design decision | 2026-11-23 |
| [0006](0006-inline-import-attributes.md) | Shared static import records and inline attributes presence | Accepted design decision | 2026-11-24 |
| [0007](0007-inline-export-node-slots.md) | Shared export records and inline optional node slots | Proposed; P2-05.03 design input | 2026-11-24 |
| [0008](0008-native-regexp-validation.md) | Owning native regexp ranges, explicit grammar stack and budget contract | Accepted design decision; full grammar continues P2-06 | 2026-11-25 |
| [0009](0009-regexp-canonical-names-and-branches.md) | Canonical scalar names and disjoint-alternative partition indexes | Proposed; P2-06.03 design input | 2026-11-25 |
