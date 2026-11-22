# Arrow、cover 与事务合同

P2-03.03 已验收，基线8af93df，见[实际 native 证据](evidence/P2-03.03.md)；后续完整 await/yield/generator 状态以 PROGRESS.md 为准。

## 语法与上下文

支持普通/async arrow 的单 identifier 与 parenthesized heads、空参数、binding patterns/defaults/final rest，以及 expression/block body。Arrow 进入 AssignmentExpression 位置，expression body 使用对应的 In 许可，参数 defaults/computed keys 保持 +In；逗号区分 parameter list 与普通 expression。Async 前缀与参数之间、head 与 => 之间的 LineTerminator 限制覆盖注释。Escaped async 不能作为 async 前缀，作为普通 identifier 按自身角色判断。

Arrow 参数始终拒绝 canonical duplicate BoundNames，computed keys/default RHS/嵌套函数不计为外层名字。Strict binding 义务与实际 use-strict/non-simple 限制沿用普通函数合同。Arrow 隔离 loop/switch/label targets 并许可自己的 return，new.target 则继承调用者的普通函数/CommonJs 环境；不能通过 arrow 引入顶层 new.target。Await/yield 的 binding 与表达式许可采用独立 context；完整 async/generator/await/yield grammar 的联调归 P2-03.04，不把 reserved word 当成普通 identifier 接受。

普通 JS parenthesized cover 使用一次表达式解析，遇到 => 才转换 binding targets、收集 BoundNames；普通 group/sequence 复用已有 nodes/ranges，不再逐层试解析整个 formal list。Async 前缀与 call 的歧义使用同步事务；确定的单 identifier head 使用 lookahead。原生入口的有效 max_depth 上限为128，超出请求不提高宿主 C 栈允许的递归深度；超深输入返回 WorkBudgetExceeded 与 owning empty Program。

ArrowFunctionExpression 追加稳定 kind 64，schema10 保留已有1–63 IDs。Shared cold function record 保存 parameters、TS reserved fields 与 body，expression-body bit 使用 kind-specific flag；HotNode 仍为四个 UInt32。Printer 按 assignment precedence 输出、区分 object expression/block、恢复 statement/postfix/constructor/NoIn 所需分组，支持两种 parens 与 optional tables 的往返。

## 同步事务与所有权

Lexer checkpoint、AST checkpoint 和 parser frame/diagnostic/scratch lengths 组合成单一 parser transaction。Begin 不复制 AST/token/comment/text 表；commit 消费最新 handle，rewind 消费该 handle 与所有更年轻 handles。Ownership、nonce、depth、buffer frontiers 和 latest 规则全部在写入前核对，foreign/stale/ABA/not-latest 操作保持有效状态。

AST 的已提交 prefix 在外层 checkpoint 前冻结；受控编辑仅限其后候选。Nested checkpoint 之前、但属于外层候选的记录编辑用 inline undo journal 保存旧 HotNode 与 cold span，rewind 先恢复编辑再截断 hot/span/extras。Cover/pattern 分类不改变 span；ErrorNode 恢复可指定包含省略 grouping 的 checked source span，两种 parens 模式因此保留相同恢复范围。只追加的新候选无需逐节点日志。finish 拒绝仍有未关闭事务的 builder；provisional NodeId 在 rewind 后必须丢弃，Tree 只在成功 finish 后发布并冻结别名。

Parser 恢复 current token、strict/await/yield/parameter/function/new.target/loop/switch/label frame、diagnostics 和各共享 scratch/cover markers 的有效长度。丢弃的 diagnostic payload 引用清除；rejected branches 不保留 provisional NodeIds、comments 或文本引用。Work 与各层唯一 nonce 单调，rollback 不降低资源消耗；超预算返回 owning、可验证的结构化失败。

## 拒绝缓存与验收

Cache 是 source-local inline scalar slots，不保存 AST/diagnostic/text。Key 包含 offset、lexical goal、Lang/source type、In 与相关 strict/await/yield/parameter/return/new.target context；不同 context 不能因为位置相同而命中。8-slot 起步，最多8192 slots/4096 entries、半满线性探测；只扩容/重排标量 cache，达到上限后可放弃新拒绝结果，semantic correctness 不依赖缓存命中。Lookup/insert/初始化/扩容/探测计入单调 work。普通 non-candidate identifiers 使用已有 scanner lookahead，不进行完整事务。

验收包括实际 native before/after、nullable/list/body-bit/旧IDs/roles/UTF-8 fields、simple/non-simple/async/NoIn/newline/strict/context 矩阵、parenthesized fallback、nested edits/commit/rewind/foreign/stale/ABA、同位置不同 context、failed-branch snapshot equivalence、预算与 hostile nesting、全部既有固定/生成回归、全量 native debug/release、实际 generated-C ABI/inline arrays，以及成功 arrow corpus 的时间/内存/指纹证据。完整 function/arrow/pattern oracle 与全 scope/async/class/module 交叉仍按后续必需子项和 G2 验收。
