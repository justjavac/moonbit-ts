# P2-05.04 实施前核对

状态：设计检查点，P2-05.03正在完成已冻结的时间/内存验收；P2-05.04仍为TODO。本文来自现有源码与已锁定的完整Yuku输入，不计作新语法实现或规范版本锁定。

## 已有基线

src/parser/new_meta.mbt已实现一/二参数dynamic import、禁止spread和多余参数、exact/unescaped import.meta及Module许可、new.target的function/arrow继承许可。Arguments使用现有first/second IDs而不发布独立参数列表；MetaProperty的两个Name边复用已有kind。P2-05.04须逐项验证Script/Module/CommonJs、function/arrow/method/field/static block/default-export islands与外层NoIn、strict、new.target、Await/Yield状态，不能把此前的局部用例当作本项完整验收。

普通`import(...)`的options是AssignmentExpression，标准with数据在该表达式内；parser不在这里执行模块加载、resolver或JSON属性值类型判断。与静态with clauses的canonical键规则分开验收。

## 当前完整参考输入

third_party/yuku_imports/manifest.json锁定f215d1f25322751162ec46219dfde5c7314396c4；下列完整源及snapshots已保留：

| 输入 | 需要核对的具体区别 |
| --- | --- |
| import-phase-call-options.module.js | evaluate/source/defer动态调用均有options；trailing comma；不能切出普通import一行冒充整个源通过 |
| import-source-from-binding.module.js | `import source from "x"`是普通default binding；`import source from from "x"`和`import source source from "x"`需要phase识别与charged lookahead |
| import-defer-normal.module.js | 普通default binding defer已由P2-05.02验收，必须继续保持 |
| import-defer-original.module.js | defer namespace语法；只能在合法Module顶层与显式扩展开关下接受 |
| import-defer-default-binding.module.js | 默认binding与phase的歧义及defer不允许default的局部诊断 |
| import-assertion-line-terminator-invalid.module.js | legacy assert的换行责任，不能套用标准with允许换行的规则 |

Yuku modules.zig的isPhaseImportBinding/peekSecond给出了完整解析区别；它是实现参考，不能代替固定TC39规范。混合TS/import-equals/type/decorators源继续保留完整依赖给P3，跨声明引用/重复导出给P4。

## 需要完成的设计和源码工作

1. 锁source-phase、deferred imports与legacy assertions的具体规范版本、原始字节、SHA256、许可和接受/拒绝矩阵；默认继续ECMA-2622025。当前尚未在本检查点确认两个提案的版本或阶段，实施前须从各自规范来源核对。
2. 设计显式native选项与AST元数据，保持标准evaluate/with的零值与旧ID。Source/defer识别必须先排除普通source/defer bindings，有限lookahead须计入work并与scanner/checkpoint同步。
3. 候选表示复用ImportDeclaration/ImportExpression现有reserved hot word存phase，保留共享五word声明记录；legacy assert可考虑在ImportAttributes内追加存在性分支。具体公开类型、schema与大小必须经实际C证明，不能把候选当作决定。
4. 新参数先按Context/frame实际责任设计：扩展开关不可随function/class islands误重置；每次新增或改变状态都须进rollback与frame矩阵。若改变ABI，在证据中明确记录，不能继续沿用P2-05.03的232B常数。
5. Builder/projection/validation、所有ordered edges、完整consumer、fixed/reference adapter、pretty/compact与diagnostics一起接入；无效phase或assert payload在构造前原子拒绝。Parser对builder默认参数显式传齐，避免重现P2-05.03的generic option wrapper。

## 验收入口

先保存同一完整源的真实失败基线，再做全部root goals/optional tables/NoIn/frame islands、exact diagnostics/byte spans、接受与拒绝、rewind/raw mutations/charged budgets、完整独立AST期望与期望变异自检。普通evaluate/import.meta继续由独立syntax-only引擎核对；提案是否受该引擎支持须先实际探测，规范/固定参考差异应单独保存，不能把engine不支持当作native错误或静默删除输入。

本项仍要求完整native debug/release、最新C/ABI与同版本合法输入的时间/独立内存证据。源码与执行产物冻结、结束后复验，再进入P2-05.05完整module组合验收。产品完全是MoonBit native；Node只作为外部参考进程，P2不执行/链接/resolve输入模块。
