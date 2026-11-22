# 原生 statement oracle 与验收合同

P2-02.06 在 P2-02.05 源码检查点 93dbbab 上实施。固定参考已经验证；独立生成 oracle、恢复/预算矩阵和本项 native 性能尚未完成。完整 functions/patterns/classes/modules/regexp 由后续依赖工作包联调，本文件不替代 G2。

## 已锁定与实际验证的固定参考

[manifest](../third_party/yuku_statements/manifest.json) 固定 Yuku commit f215d1f25322751162ec46219dfde5c7314396c4 的 12 对完整 source/snapshot 与 MIT notice，共 25 个文件。所有源是 ASCII Git blobs，没有截取不支持的部分或改写换行；仅对这些源，上游 UTF-16 offsets 与本实现 byte offsets 数值相等。来源包含 contextual let/for、CommonJs return、switch/catch/else/block/function 与 source-order comments。

src/bench/statement_oracle_main 的当前 native executable 验证 12/12 pairs、119 个实际 nodes 和 24 次 pretty/compact fixed-point round trips。原有 expression-only adapter 的 before 为 2/12；after 为 12/12，原始命令见 docs/evidence/p2-02-06-reference-{before,after}.json。导入参考不执行 Yuku，native comparator 独立消费上游原始预期。

src/internal/exprcheck/statements.mbt 对普通 declarations、block/simple functions、controls/clauses/jumps 逐字段/type/span/nullability/list-order 核对，补充其所需 ordinary expressions。Unknown/missing fields 必须失败，不能通过只比较 type 或删除未知字段达到通过。

comment_metadata.mbt 区分两种上游已验证形状：misc/js 的 global raw comments 是 type/value/start/end 四字段；comments fixtures 的 placed comments 还有 position/sameLine，并出现在对应节点上。两者都逐 raw/span/kind/order 核对。Placed comments 额外验证 before/after 的相对 node span、ASCII 换行关系和 sameLine；inside 要在 node span 内且上游 placement bit 为 false。检查全部 placement 字段及 global identity 后才生成语法字段投影，本地 AST 继续持有全局 source-order comment table。该适配不宣称本地提供 per-node attachment API。

两个新增 native tests 核对合法四字段/六字段 contracts，以及错误 raw、position、sameLine、unknown metadata/grammar fields、partial placement 的拒绝。连同原有表达式适配器 tests，当前定向 release 为 4/4。生成语料的 Unicode/CRLF/escaped identifiers 必须使用实际 byte coordinates 与明确的行终止符规则，不能沿用 ASCII 坐标近似。

## 下一步：独立生成模型

生成器放在 internal/native test support，生成逻辑使用 MoonBit；预期由 grammar 模型或固定外部快照计算，不能调用当前 parser 或 AST builder 自动填入预期。可使用已经核对的 Json::object/array/null APIs 构造预期；native driver 保存 seed、source、options、预期/实际摘要、最小失败输入与 checksums。

| 模型 | 预期与组合 |
| --- | --- |
| 基础 list/statements | empty、ordinary expression、var/let/const/simple binding、block；共享 source-order，不把 clause 当 list item |
| 条件与 loops | if/else 最近绑定、while/do、classic-for 三 nullable clause 的八种 presence masks、必需 semicolons、NoIn/+In islands、for-in/of simple target 与 declaration shapes |
| clauses | switch 的 ordered cases/default/consequents、try 的 catch/finally presence、catch optional binding、with 的 sloppy/strict goals |
| jumps/labels | throw no-LineTerminator、return/skip argument、break/continue/label 的 scope 和 iteration targets、函数隔离、debugger |
| directives/Annex B | exact raw/escaped/grouped/extended/non-prologue、普通 block、retroactive simple header/legacy strings、sloppy if/label functions、strict 对照 |
| syntax policies | Script/Module/CommonJs、preserve_parens 两种、tokens/comments 开关；AST/raw/span/acceptance 除显式 paren nodes 和指定 tables 外一致 |
| trivia/coordinates | LF/CRLF/Unicode 行终止符、line/block comments、escaped identifiers；keyword no-LineTerminator、ASI continuation 与 source UTF-8 责任 |

采用有界递归模板与确定 seed；生成时以输出 bytes 的当前位置记录每个 required/nullable node span，initializer 和 RHS 按规定的 Expression/AssignmentExpression 参数建模。Parenthesized wrapper 的两种 AST 策略单独建模，不能从 parser 的树删除节点来产生另一预期。Scope、strict、loop/switch/labels 由独立模型决定；invalid forms 具有明确的 grammar/local diagnostic 预期。

恢复矩阵需覆盖 EOF、extra/missing brace、missing clause/body/header、newline jumps、重复 default/label、错误 declaration/for-head 与保留 caller-owned tokens。普通恢复须到达已知后续 anchor（例如 debugger），保持 owning old snapshots；终止 node/work/depth 预算则验证 bounded empty Program/稳定诊断，不要求继续解析 anchor。Generated/raw mutations 的复现与来源分开记录。

## 本项最终 native 验收

每种已登记普通 statement 都要有接受/拒绝、typed fields/byte spans/source-order、ASI/NoIn/context 证据；functions/classes/patterns 完整联调仍由 G2 关闭。先运行窄 tests，再完成全量 check/build/info/fmt、固定/生成 oracle 与已有 expression reference 回归。

新增成功基准应合并已验证的 declarations、controls、clauses、directives 与 statement-list 语料，使用明确的 Script/Module goal；不把 strict-invalid 的拒绝路径计入成功吞吐。记录 actual node count、source bytes/checksum、原生可执行物与 C/source fingerprints，再采集 parse、print、consume/release、batch 和独立 PID memory。Release/core/tables 的口径必须与 raw reports 对应；本项完成前不能复用 .05 timing 当 .06 成绩。

Current public AST/schema 与 native C ABI 未由参考适配器改动。最后复查测量指纹、所有 required 子项与证据路径，完成 P2-02.06 和 P2-02 父项后才进入 P2-03.01；G2 与 Windows/Linux/macOS 整体性能仍按阶段验收。
