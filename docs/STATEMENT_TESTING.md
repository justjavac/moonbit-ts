# 原生 statement oracle 与验收合同

P2-02.06 在 P2-02.05 源码检查点 93dbbab 上实施。固定参考、独立生成 oracle、恢复/预算和综合语料的本项 native/C/时间/内存验收已通过，见 [完整证据](evidence/P2-02.06.md)。完整 functions/patterns/classes/modules/regexp 由后续依赖工作包联调，本文件不替代 G2。

## 已锁定与实际验证的固定参考

[manifest](../third_party/yuku_statements/manifest.json) 固定 Yuku commit f215d1f25322751162ec46219dfde5c7314396c4 的 12 对完整 source/snapshot 与 MIT notice，共 25 个文件。所有源是 ASCII Git blobs，没有截取不支持的部分或改写换行；仅对这些源，上游 UTF-16 offsets 与本实现 byte offsets 数值相等。来源包含 contextual let/for、CommonJs return、switch/catch/else/block/function 与 source-order comments。

src/bench/statement_oracle_main 的当前 native executable 验证 12/12 pairs、119 个实际 nodes 和 24 次 pretty/compact fixed-point round trips。原有 expression-only adapter 的 before 为 2/12；after 为 12/12，原始命令见 docs/evidence/p2-02-06-reference-{before,after}.json。导入参考不执行 Yuku，native comparator 独立消费上游原始预期。

src/internal/exprcheck/statements.mbt 对普通 declarations、block/simple functions、controls/clauses/jumps 逐字段/type/span/nullability/list-order 核对，补充其所需 ordinary expressions。Unknown/missing fields 必须失败，不能通过只比较 type 或删除未知字段达到通过。

comment_metadata.mbt 区分两种上游已验证形状：misc/js 的 global raw comments 是 type/value/start/end 四字段；comments fixtures 的 placed comments 还有 position/sameLine，并出现在对应节点上。两者都逐 raw/span/kind/order 核对。Placed comments 额外验证 before/after 的相对 node span、ASCII 换行关系和 sameLine；inside 要在 node span 内且上游 placement bit 为 false。检查全部 placement 字段及 global identity 后才生成语法字段投影，本地 AST 继续持有全局 source-order comment table。该适配不宣称本地提供 per-node attachment API。

两个新增 native tests 核对合法四字段/六字段 contracts，以及错误 raw、position、sameLine、unknown metadata/grammar fields、partial placement 的拒绝。连同原有表达式适配器 tests，当前定向 release 为 4/4。生成语料的 Unicode/CRLF/escaped identifiers 必须使用实际 byte coordinates 与明确的行终止符规则，不能沿用 ASCII 坐标近似。

## 已实现的独立生成模型

src/internal/stmtmodel 的 MoonBit 生成器按独立 grammar fragments 组合源与 ESTree JSON。预期不调用当前 parser 或 AST builder；每次组合按实际 UTF-8 byte length 重定位全部 start/end。src/internal/exprcheck/generated_roles.mbt 从独立 parent/field 推导 Binding/Name/Reference，完成逐字段核对后再检查每个实际 Identifier 角色。失败消息保留 case/seed/源与字段差异。

| 模型 | 预期与组合 |
| --- | --- |
| 基础 list/statements | empty、ordinary expression、var/let/const/simple binding、block；共享 source-order，不把 clause 当 list item |
| 条件与 loops | if/else 最近绑定、while/do、classic-for 三 nullable clause 的八种 presence masks、必需 semicolons、NoIn/+In islands、for-in/of simple target 与 declaration shapes |
| clauses | switch 的 ordered cases/default/consequents、try 的 catch/finally presence、catch optional binding、with 的 sloppy/strict goals |
| jumps/labels | throw no-LineTerminator、return/skip argument、break/continue/label 的 scope 和 iteration targets、函数隔离、debugger |
| directives/Annex B | exact raw/escaped/grouped/extended/non-prologue、普通 block、retroactive simple header/legacy strings、sloppy if/label functions、strict 对照 |
| syntax policies | Script/Module/CommonJs、preserve_parens 两种、tokens/comments 开关；AST/raw/span/acceptance 除显式 paren nodes 和指定 tables 外一致 |
| trivia/coordinates | LF/CRLF/Unicode 行终止符、line/block comments、escaped identifiers；keyword no-LineTerminator、ASI continuation 与 source UTF-8 责任 |

实际 driver 为 src/bench/statement_generated_main。Seeds 0/7/63、空格/LF/CRLF/无换行与有换行 block comment/U+2028 六种 trivia、Script/Module/CommonJs、两种 preserve_parens 与四种 comments/tokens policies 共通过 19,008 次 AST/span/role/table 检查、9,504 次 pretty/compact fixed-point round trips，累计 138,240 个实际 nodes。全量 release build 后的 native stdout/参数/退出码见 [generated final report](evidence/p2-02-06-generated-final.json)。每 seed/paren 的 Script/Module/CommonJs 源数为 270/246/276；source checksum 为 12368467855667793521。定向 model release test 1/1 另核对 seed0 全矩阵的 parser token 表与直跑 Scanner trace 一致；相同 lexer 的入口一致性检查不作为独立 token oracle。

采用有界模板与确定 seed；initializer 和 RHS 按规定的 Expression/AssignmentExpression 参数建模。Parenthesized wrapper 的两种 AST 策略单独建模，没有从 parser 的树删除节点产生另一预期。Scope、strict、loop/switch/labels 由独立模型决定；完整 function/class/pattern 的递归联调继续在后续工作包完成。

src/internal/stmtcheck 的三个实际 release tests 全部通过。32 个固定错误 × 三 goals × 八 policies 共 768 次，覆盖 extra/missing brace、missing clause/body/header、newline jumps、重复 default/label、错误 declaration/for-head；核对指定 code、有效树/source spans 与后续 debugger anchor。3,174 次 generated node/work/depth 终止组合核对 bounded owning empty Program，并验证旧 source/tree/print 不变；终止预算不要求继续解析 anchor。6,048 次 grammar-byte mutation 使用固定 PRNG，覆盖 0xff replacement/deletion/closing-brace insertion、三 goals/两 token policies 与 max_nodes512/max_depth32/max_work8000，核对有效存储、诊断 span 和 revision ownership。见 [recovery tests](evidence/p2-02-06-recovery-tests.json) / [model tests](evidence/p2-02-06-model-tests.json)。

## 本项最终 native 验收

每种已登记普通 statement 都要有接受/拒绝、typed fields/byte spans/source-order、ASI/NoIn/context 证据；functions/classes/patterns 完整联调仍由 G2 关闭。先运行窄 tests，再完成全量 check/build/info/fmt、固定/生成 oracle 与已有 expression reference 回归。

src/bench/frontend/statement_all_corpus.mbt 合并五份已验证 family corpus，并在每 bundle 增加独立 Block；明确使用 Script，sloppy With/Annex B 在成功语料中实际解析。保留 parens 时每 bundle 258 nodes/10 comments，另有 Program/global comment；sizes 1/16/128 的最大样本为 33,025 nodes。定向 native corpus test 核对全部普通 statement kinds、strict flags、comments 与 pretty/compact fixed point。源生成在计时前，解析/打印/消费释放/batch、两 token policies、独立 PID memory 与实际 C ABI 分别验收；本项不复用 .05 timing。

最终全量 native debug/release 436/436、15 条 verification commands、双 C ABI 与 53 个采集前后 SHA256 通过。33,025 nodes/157,500 bytes 的 parse-core median off/on 为 4.684/5.247 ms；consume-release median 11.212/11.717 ms，但 p95/p99 达 48–53 ms，batch10 达 437.277/455.665 ms。Private retained Δ 为 1.9609375/2.90625 MiB，after-release Δ 为 0.51171875/0.890625 MiB；这些 raw tails/分组/OS 保留继续在 P8-01 跟踪。

Current public AST/schema 与 native C ABI 未由参考适配器改动。测量指纹、全部六个 required 子项与证据路径已自检，P2-02.06 和 P2-02 父项 DONE，下一 P2-03.01；G2 与 Windows/Linux/macOS 整体性能仍按阶段验收。
