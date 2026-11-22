# 原生 binding / assignment pattern 合同

P2-03.01 从源码检查点 af3757e 开始，当前 DONE，见 [完整原生证据](evidence/P2-03.01.md)。基本声明/catch 的共用 binding hook 随 pattern 核心先接入；P2-03.02 使用 primitive 接入完整函数参数，for 头/for-await 和声明/catch/函数上下文的最终联调仍在 P2-03.06。本项不关闭整个函数或 statement 交叉 grammar。

## 字段、角色与未发布转换

AST schema 8 保留 1–57 IDs，追加 ArrayPattern / 58、ObjectPattern / 59、RestElement / 60、AssignmentPattern / 61、PatternProperty / 62。Array/Object patterns 使用 shared extras range；rest 使用一个直接 child；default 使用 left/right 两直接 child；property 使用 key/value 和 shorthand/computed 两 bits。实际双 C ABI 保持 HotNode16 / Span8 / NodeData48；frontend 的 GroupOrigin/CoverError 都为12B inline value。

Builder 仅在 finish 之前允许重新分类 cover nodes、调整 IdentifierRole 或把 diagnosed invalid target 替换为 ErrorNode。转换保持原 NodeId、span、children/source-order，不复制整个 AST 或 token tables；每次编辑先检查生命周期、旧 kind 与 metadata。finish 冻结所有别名，已发布 Tree 与旧 revision 不得变化。Tree 和 Builder 的 typed projections 共用纯数据投影函数，不能为每次窥视创建 heap Tree。

Binding targets 的 Identifier 变为 Binding；assignment targets 保持 Reference。非 computed key 为 Name，computed key 和 initializer RHS 是普通表达式，转换不遍历这些表达式岛。嵌套 array/object/default/rest 按 target 字段递归；strict eval/arguments、lexical let、members、optional chains 与分组的许可按 binding/assignment context 区分。Scope duplicate-name 语义另归 P4，函数头的 duplicate/strict obligations 归 P2-03.02/.04。

## 语法与延迟错误

Array 支持 elisions、nested patterns、default 和 final rest；object 支持 init/shorthand/computed/default 和 final rest。Rest 禁止 initializer、非末位与 trailing comma。Object binding rest 只允许 BindingIdentifier，object assignment rest 只允许 simple assignment target；array rest 可包含 nested patterns。Default 只允许 `=`；computed keys/default RHS 为 +In expression islands，for initializer 的外层 NoIn 保持现有合同。

已完成 array/object literals 共用 cover 输入，遇到赋值 `=` 时在 RHS 解析前转换合法左侧。`({a=1})` 的 CoverInitializedName 与 object 的重复 __proto__ 先保留 source-local 延迟错误，只有对应容器仍为 ObjectExpression 时才报告；真正的 pattern 不继承 object-literal 的错误。普通 expression/call/member/update、compound assignment、grouped pattern root 继续按各自规则拒绝非法目标。

省略 paren nodes 时，用按 NodeId 排序的内联 source-local group marks 保留分组来源，不能由 AST 删除括号后丢失 binding/target 约束。Rest 后逗号由语法消费时保存 source-local NodeId marks；不另扫整份字符串，不将调试记录暴露为公共语法 flags。这些 scratch/diagnostics/markers 的事务回滚与单调 nonce/work 合同由 P2-03.03 接入；转换只编辑当前未发布候选，checkpoint 前的已提交前缀不得改写。

## 本项验收

先保存 native CLI 的实际 before/after。新增 tests 对嵌套字段、binding/reference/name 角色、UTF-8 spans、elisions、default/rest、trailing comma、strict/分组/optional targets 逐项核对；两种 parens/三 goals/四 tables 与 pretty/compact 输出保持接受结果和 source-order。恢复/预算保留有效存储和已知后续 anchor，旧 owning snapshots 不变。

本项需要全量 native check/test/release/info/fmt、既有固定/生成 statement/expression 回归、当前 C 的 HotNode/Span/NodeData 与 converter 表示、真实成功 pattern corpus 的时间/内存/指纹证据。Native 比值、完整函数/arrow 与跨系统门禁仍按后续阶段验收，不沿用先前语料的性能数字。
