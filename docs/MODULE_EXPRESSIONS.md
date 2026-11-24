# 原生模块表达式与版本化扩展

P2-05.04 已验收 DONE；基线 `2e255bc`。762native debug/release、19commands、202完整C记录含26本项定义、6000原始samples/六PID/724测量期unchanged与最终机器审核通过，原件见[证据](evidence/P2-05.04.md)。默认 ECMA-262 2025、扩展关闭；输入只解析。下一模块综合验收的设计输入见[草案](MODULE_TESTING_DRAFT.md)，完整JS/TS与跨系统仍按PROGRESS推进。

## 固定版本

原始完整规范、README、许可及 SHA256 见 `third_party/module_proposals/manifest.json`，核对命令为 `moon run --target native tools/lock_module_proposals.mbtx --check`。

| 配置 | 固定来源 | 语法责任 |
| --- | --- | --- |
| source-phase `Tc39V1` | tc39/proposal-source-phase-imports `360899f1a810d9d68753ea5e968bad51365ea510` | `import source Binding from String;`；`import.source(AssignmentExpression)`，无 options、尾逗号或静态属性 |
| source-phase `YukuV1` | Yuku `f215d1f25322751162ec46219dfde5c7314396c4`，已锁完整 modules.zig 与源/snapshots | 同一 source binding 限制；动态 options/尾逗号和静态 with 属性按 Yuku 的明确组合扩展接受 |
| deferred imports `Tc39V1` | tc39/proposal-defer-import-eval `6fefd29d9698595d4e345fee226c78ecb03e2a25` | 静态只允许 `import defer * as Binding from String WithClause?;`；动态一/二 AssignmentExpression、尾逗号 |
| import assertions `Legacy2021` | tc39/proposal-import-attributes `69183bda2ecbac7f7ed71d961d8d8820c56e3c0b` | assert 的 identifier/string 键、string 值、canonical duplicate；module specifier 与 assert 之间禁止 LineTerminator |

默认标准 evaluate import 的 options/尾逗号继续按 ECMA-262 2025。旧 source-phase 文本中的 evaluate production 不覆盖现行基线。Legacy2021 的静态 assert 可与已启用的 deferred / Yuku source 配置组合；Tc39V1 source 仍禁止静态属性。此组合是本项目明确的配置合同，不宣称原提案已经合并为 ECMA 标准。

## 表示与上下文

`ImportPhase` 是 Evaluate/Source/Defer 的标量，编码 0/1/2；占用现有 ImportDeclaration 与 ImportExpression 的第三个热 word。三个实际C单元确认旧kind IDs、16B热记录/8B span、五word import record、NodeData48/ImportAttributes12/NodeSlot8保持；Context248包含三个只读配置，Arguments40/Frame48/State120/Checkpoint288保持。`Tree::import_phase`公开typed scalar，既有NodeData子边形状保留。phase不成为标识符子节点。

原生CLI选项：`--source-phase off|tc39-v1|yuku-v1`、`--deferred-imports off|tc39-v1`、`--import-assertions off|legacy-2021`。三者默认off且独立。完整示例：[module-expressions.module.js](../examples/module-expressions.module.js)，实际print命令及输出见[evidence](evidence/p2-05-04-example-command.json)。

`ImportAttributes::LegacyAssert(range)` 与 `Absent`、`Present(with range)` 保留三种不同存在性，包括显式空 clause。热 presence word 是 0/1/2。共享 imports/reexports 的构造、投影、验证、子边、consumer 和 printer 均须处理它；禁止把 assert 打印成 with 或遗漏空 clause。

三种配置是 parse/result 的独立公开参数，Context 中只读。function/arrow/method/field/static-block frame 与 parser checkpoint 不修改配置；可变 Await/Yield、NoIn、strict、new.target、HomeObject 和所有 scratch 仍遵循现有 frame/transaction。新配置在拒绝语言、预算停止和外部 tree adoption 时也保留。

有限 source/defer lookahead 计入 work，并恢复 scanner checkpoint。`import source from 'm'`、`import defer from 'm'` 是普通默认 binding；`import source from from 'm'` 是 source phase，绑定 from。source 只允许一个 binding；defer 只允许 namespace。错误结构保留 RECOVERED 和 diagnostics，printer 拒绝。构造前检查字段耦合和容量，未知 phase/presence 的 raw payload 被拒绝。

## 验收

六个已锁完整源先记录真实 native 失败基线，再分别核对 off / Tc39 / Yuku，完整 options 源在 Tc39 下的拒绝记录为已解释差异。全部 root goals、collector/parens、function/arrow/method/class islands、NoIn、参数 Await/Yield、new.target、exact/unescaped meta、恢复 anchors、charged stops 与 composite rollback 必须验证。

固定和独立生成期望同时检查 phase、属性句法、所有 ordered edges/roles/raw spans，pretty/compact 语义往返及 fixed points。标准输入另用独立 syntax-only 引擎；提案支持先探测并记录，不执行或 resolve 输入。最终 native debug/release、生成 mbti、真实 C/ABI、合法相同配置的时间/独立内存及输入指纹检查完成后才登记 DONE。
