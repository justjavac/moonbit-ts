# Native lexer 差分与 fuzz 契约

P1-11 的校验由 src/internal/lexcheck 与 src/bench/lexcheck_main 实施，所有测试、扫描器与驱动编译为 native。维护和进程编排使用 .mbtx。

## 固定 oracle

38 个 fixture 独立指定 source bytes、parser-supplied lexical goals、TokenKind 稳定 ID、半开 byte span、全部 flags、comments / diagnostic spans，以及按需 identifier / string / regexp / template / JSX 值。38 个 trace 包含 181 个 token（含 EOF），next 与 peek 两种入口合计核对 362 次固定 token 结果。

其中选择的 Yuku token snapshots 来自固定 commit f215d1f，完整原始测试数据与 MIT notice 在 third_party/yuku_lexer。适配原始预期时显式补 native EOF、转换为原始 UTF-8 byte coordinates并提供 caller goals。其余用例按 ECMA-262 2025 / JSX lexical grammar 与已有 recovery 契约写明预期，不由当前 scanner 生成。

| 分类 | 核对范围 |
| --- | --- |
| lexical-valid | token / span / flags / values 与空词法诊断 |
| lexical-invalid | 已约定的 Unknown / recovery extent与稳定词法错误 / raw encoding spans |
| parser-context-dependent | escaped keyword、legacy escape、invalid template TV 等交给 parser 上下文 |
| parser-invalid | 如 `let = )`、Module 下的 `<!--x`，词法合法性不等于 grammar 接受 |
| semantic-invalid | 重复 lexical binding 仍可扫描，early error 由后续 binder 阶段验收 |

当前是固定参考 trace 的差分，不是运行完整 Yuku / TypeScript 的动态差分。Yuku JS token view 不含 EOF并使用 UTF-16 offsets；raw lone-surrogate JS string 与原生 UTF-8 source 的责任不同。TS closing-angle splitting 属于 P3 parser，regexp pattern grammar 属于 P2-06，JSX child lowering 属于 P5。

## 两类确定性 fuzz

生成式 oracle 使用固定、已关闭的 lexical productions 构造 source，独立平移预期 spans，组合六类 trivia / comments并设置换行位。每个 production 使用相同固定 options，以换行隔开 line-comment 尾部，避免用错误的输入组合制造虚假的 lexer 差异。invalid / 尚未关闭的 production 不随意拼接。固定 LCG / seed / case / source 文件 hash 可复现输入。

raw mutation 从固定 source 删除、插入、翻转位、截断、重复结构字节或生成 arbitrary bytes。它不以随机输入是否为合法程序作为成功条件；核对有界推进、所有 span 与 flags、owning subview coordinates、七种目标切换 round-trip、nested checkpoint、pending peek、retention options、diagnostic / comment 等价和稳定 EOF。raw mutation 是 metamorphic 验证，不伪称独立语言 oracle。

release suite 固定三个 seed：1、1592594996、3735928559，各执行 4,096 个八段生成用例与 16,384 个 mutation，共 12,288 / 49,152。报告保留每组实际 token 检查数、输入 FNV-1a64 校验（不是密码学 hash）、完整固定 trace 与执行时间；源码和 executable SHA256另由证据快照保存。驱动时间包括 fixture / 值 / fuzz 构造，不作为 lexer 吞吐成绩。

## 失败与回归

native driver 失败时输出原始 hex、seed / case、失败类别。raw 失败使用最多 512 次 predicate 调用的 delta debugging，记录剩余字节与是否达到 byte-deletion 1-minimal；预算耗尽不宣称全局最小。独立固定 / 生成 trace 的 token oracle 失败保留完整输入和 fixture ID，不在删除字节后沿用旧 spans。

tools/fuzz_lexer.mbtx 将失败原样保存到 _build/lexer-fuzz-failure.json；成功历史报告使用 --report 的新路径并拒绝覆盖。已修复的原始失败登记为 test/fixtures/lexer/regressions/goal-eof-replay.json，并有 JSX 回归测试。该失败为 tag→Script 由于 HTML / hashbang trivia 到达 EOF后，不能返回 tag；修复后的 EOF guard 根据实际 trivia replay 规则重读。

```powershell
moon test --target native src/internal/lexcheck src/lexer/jsx_test.mbt
moon build --release --target native src/bench/lexcheck_main
moon run --release --target native --deny-warn tools/lock_lexer_fixtures.mbtx --check
moon run --release --target native --deny-warn tools/fuzz_lexer.mbtx _build/native/release/build/bench/lexcheck_main/lexcheck_main.exe
_build/native/release/build/bench/lexcheck_main/lexcheck_main.exe replay 137 3c212d2d1d78
```

最后一条是 Windows 的实际 native 产物路径；其他系统使用相应 build 产物。Linux / macOS 不从 Windows 结果推定通过。
