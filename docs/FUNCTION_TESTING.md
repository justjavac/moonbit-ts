# Function、arrow、pattern 与事务验收合同

P2-03.07 DONE，源码基线 `e3d2020`。本项已通过 P2-03.01～.06 的整体 oracle、恢复和综合 native 验收；588双模式测试、6,000raw samples、六memory PID、双C ABI与235测量指纹复验及最终机器审核通过，实际证据见 [P2-03.07](evidence/P2-03.07.md)。纯 MoonBit native；固定参考读取原始 snapshot，不运行 Yuku、Node 或 npm。

## 已取得的实际证据

`p2-03-07-reference-complete.json` 已核对36个本阶段完整原始源的接受结果，19个成功参考在两种token策略下38次完整AST检查、76次逐字段打印往返。17个负例中6个诊断span序列、4个原始恢复Program完全相同，其余差异逐项保留；当前本地恢复合同另由完整AST、锚点、状态和预算测试验证，未宣称全部负例恢复树与Yuku相同。

三个完整Class源保存在manifest.deferred，必需归P2-04.05。`using-var.js` 的原始Script在Yuku接受；固定Tc39V1规范不允许Script根资源声明，本实现原目标保持InvalidResourceScope，另以明确CommonJs wrapper目标做全字段shape对照。原始源、snapshot和目标不改写。

`p2-03-07-generated-initial.json` 已通过12,024个生成source/goals/parens/extensions组合、48,096次独立AST/span/role/table检查、24,048次pretty/compact逐字段往返；实际消费1,086,768个nodes。每次往返检查全reachable typed payload、syntax flags、raw values、roles、nullable slots、ordered children和comment raw order，再检查fixed point。

新增5,208次有界事务变异、8次完整non-async-arrow恢复AST、64-entry formal名字frontier和64个连续async generators的复用检查已通过。后者的name/slot/general scratch容量均为128，64个rejection/checkpoint、61,450 work、7,426 nodes；临时frontiers和所有grammar frames恢复。容量与OS计数均不被当作动态allocator/RC或无泄漏证明。

综合语料每bundle使用六family和七个额外隔离Block，保留parens时2,347 nodes。实际三规模1/4/32为2,348/9,389/75,105 nodes和7,986/31,731/253,351 bytes；去掉parens为2,325/9,297/74,369 nodes。完整decode/grammar/type/role/print及正式时间/内存/C证据已通过；4→32组core非线性增长与batch分组现象保留供P8定位，未宣称性能已收敛。

## 固定参考

从既有 Yuku commit `f215d1f25322751162ec46219dfde5c7314396c4` 导入本阶段适用的完整 function/async/arrow/pattern/using 源和 snapshot，保留 MIT notice、原始换行与 SHA256。正负例都登记接受预期，不能截取失败片段或重写上游期望来通过。Class、export、TS 专属源由其依赖任务验收。

逐字段检查 function declaration/expression、async/generator/arrow expression-body、nullable name/return/type slots、params/body、Await/Yield/delegate、Array/Object/Assignment/Rest patterns、Property kind/method/shorthand/computed、Super/MetaProperty，以及共享 expressions/statements/heads 的 type/span/child order/raw/cooked。未知或缺失字段失败；computed/default RHS 仍是表达式，不能当成 Binding。

成功 snapshot 保留原始 comments、scope goal 和 parens 策略；上游 ASCII 源的 UTF16 offsets 才与本地 byte offsets数值相等。错误 snapshot 的诊断与恢复分别核对：诊断消息和 Error/Missing 表示若与本地契约不同，记录明确差异，并用独立 source/span/后续锚点期望验证本地树；禁止通过删节点或吞字段伪造全树相同。既有 await-in-non-async-arrow 负例必须补充实际恢复树证据。

## 独立生成模型

延伸 `src/internal/stmtmodel` 的 grammar fragments，预期来自规范 production 与实际 UTF8 byte lengths，不能调用当前 parser/AST builder 生成预期。交叉覆盖普通/async/generator functions、ordinary/async arrows、binding/assignment patterns、complex/default/rest/computed params、methods/accessors/HomeObject、new.target、await/yield、NoIn、完整 heads 和显式 Tc39V1 resources。

至少验证三 source goals、两种 parens、token/comment开关、确定性 seeds、Unicode/escaped names 与 newline/comment trivia。角色从独立 parent/field 推导：函数/箭头参数、binding patterns、default RHS/computed keys、method keys、labels/member names的 Binding/Reference/Name分别检查。Pretty/compact printer要通过 parse与fixed point，保留依赖目标和扩展开关；不能仅比较 node counts。

## 错误、事务与所有权

独立负例覆盖 canonical duplicate/strict/non-simple prologue、rest/default placement、非法assignment target、async/newline/await/yield frame、for/resource heads与单条statement位置，验证真实diagnostic byte span与后续恢复锚点。错误树必须通过typed storage/edges验证；预算终止按owning empty Program契约验收。

复验同步lexer/AST/parser事务，包含nested commit/rewind、prefix edits、stale/foreign/ABA/latest预检、单调work/nonce、source/AST/comment/token旧snapshot、scratch buffer有效长度与peak、failure/cache同位置context隔离。确定性grammar/raw fuzz在bounded work/nodes/depth下必须终止并保持有效source/diagnostic spans和旧generation；不把正常拒绝算为fuzz失败。

## Native验收

完成窄回归、全量debug/release、check/build/info/fmt、原有expression/statement固定和生成oracle，再运行本项固定和生成driver。使用新的综合成功语料，先验证实际AST/roles/kinds、冻结source/input/executable，再记录6,000 raw timing samples、六个独立memory PID、生成C ABI和完整相关函数定义。三规模、token off/on、两轮反向顺序、core/consume-release/print/batch边界和tails分别保留。

P2-03父项只有本项必需证据通过后才能关闭。完整class/module/regexp、G2、动态allocation/RC/CPU性能收敛与跨系统验收继续其必需任务。
