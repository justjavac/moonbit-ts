# using / await using 的固定扩展合同

P2-02.05 实施版本、开关和能力诊断；完整 grammar、AST 和 printer 在 P2-03.06 接入，完整 source-goal/class/export contexts 在 P2-04/P2-05/P2-07/G2 联调。释放 lowering 归 P5-07，类型协议与 lib 归 P6/P7。下列语法规则是后续实现合同，当前没有资源声明 grammar。

## 来源与开关

基础语言保持 ECMA-262 2025。扩展选择 `ResourceManagement::Tc39V1`，版本由 [manifest](../third_party/resource_management/manifest.json) 的原始字节与 SHA256 定义。2026-11-22 取得的 [spec.emu](../third_party/resource_management/spec.emu) 与 upstream README 保留原文，协议为 [BSD-3-Clause](../third_party/resource_management/LICENSE)。Source URL 指向 upstream main，稳定依据是本地快照及 hash；不把 URL 当 immutable commit，也不从 upstream README 的 Stage 3 / March 2023 标签推断当前全球 TC39 状态。该草案不归入某一正式 ECMA 版。

| 接口 | 默认与当前行为 |
| --- | --- |
| `parse(..., resource_management=Disabled)` | 默认；与省略选项相同。KwUsing 可作为普通 IdentifierReference/BindingIdentifier/IdentifierName |
| `parse(..., resource_management=Tc39V1)` | 显式请求；目前返回单个 UnsupportedSyntax（1007）、空 Program、span [0,0)、参数 `resource-management-tc39-v1`，未扫描或收集 token/comments |
| CLI `--resource-management off` | 默认；与省略参数相同 |
| CLI `--resource-management tc39-v1` | 与 API 的能力失败相同，退出码 1；print 不输出空树的伪成功结果 |
| 其它版本 / 缺少值 | 参数错误，退出码 2 |

`ParseResult.resource_management` 保存调用者选择，包括明确的失败结果；`from_tree` 默认 Disabled 并允许外部调用者保存选择。Lang、source goal、native target、扩展版本分别指定；扩展名、Module strict 和 keyword 表不隐式启用资源声明。完整实现前的启用请求整体返回能力诊断；P2-03.06 接入后才执行全部扩展 grammar，释放语义继续由下游阶段完成。

## grammar 与上下文

快照的 `sec-let-and-const-declarations`、`sec-for-in-and-for-of-statements`、`sec-exports` 为规则来源。Using/await 的关键字位置必须是未转义的原始 spelling；ordinary name/property roles 的 escape 按既有规则处理。Lookahead 计入单调 work，使用已有 checkpoint/cached token 合同，不复制 AST 或名称字符串。

| production | 规则与必需验收 |
| --- | --- |
| UsingDeclaration | `using [no LineTerminator here] BindingList ;`；BindingIdentifier、必需 initializer，不接受 BindingPattern；保留 comma list、NoIn 与 ASI |
| AwaitUsingDeclaration | `[+Await] await [no LineTerminator here] using [no LineTerminator here] BindingList ;`；refined cover head，普通 await expression 不误判为 declaration |
| ordinary using | `using;`、`using(x)`、`using.x`、`using=1`、`using\nx` 和 `for(using of xs)` 保持名称/表达式解释；classic `using of = value` 与 `using of of xs` 排除规则分别核对 |
| lexical 位置 | statement-list / 允许的 for-head 接受；单条 if/loop/with/label body 不受 Annex B 放宽，Annex B 只适用于规定的普通 function declarations |
| for-head | 单 binding、无 initializer 的 resource for-of；for-in 不允许资源声明；classic-for BindingList 有 initializer。区分异步 iteration 与异步 resource hint，两种 await bits 独立 |
| source goal | Script 顶层按快照拒绝；Block/CaseBlock/ForStatement/ForInOf/FunctionBody 等指定生命周期位置接受；Module 顶层可接受，await-using 仍需要 +Await；CommonJs 使用同步 wrapper function body，不自动具备 +Await |
| local early errors | BoundNames 禁止 let 或重复 canonical names；strict/await/yield 保留名按实际 frame 校验；Script 顶层、for-in、patterns 与 export 限制各自诊断 |
| export | `export using` / `export await using` 按快照 ExportDeclaration 的 lookahead 限制拒绝，不照搬 ordinary export 或 TS modifier 规则 |

完整 await/yield/function/arrow contexts 先由 P2-03.02～.04 完成；class static block/field initializer 限制由 P2-04 接入。非 async 内层 function/arrow 恢复各自 Await，不继承 Module 的顶层 Await。类型语法、ambient/d.ts 与 TS 路径在 P3/G3 对照固定 TS 6.0.3。

## AST、打印与运行语义

P2-03.06 为现有 VariableKind 添加 Using/AwaitUsing，保留 Var/Let/Const 稳定 IDs；declarations 继续使用 VariableStatement/VariableDeclarator 的直接 IDs/共享 extras。ForOf `FOR_AWAIT` 表示 iteration，resource kind 表示资源 async hint。Schema/diagnostics 版本、typed builder/validate/child order、printer 与真实 native C 一起验收；不为每个 resource 建 heap record 或提前解码名称。

Printer 输出必需空格、semicolons 和 raw 名称；省略 parentheses 时恢复会改变 declaration lookahead 的 ordinary using 分组。P4 scope 检查 lexical bindings、重复声明、captures、read/write；parser 的局部 BoundNames 与 binder 的整个作用域冲突分别验收。

P5-07 依据词法生命周期生成释放栈，按逆登记顺序 dispose，覆盖正常完成、return、throw、break、continue、嵌套 scopes 和每次 for-of iteration。异步 hint、null/undefined、方法查找/调用次序、释放异常与 SuppressedError 链使用 JS 引擎/独立输出 oracle 核对。原生编译器不执行 JS 资源协议；MoonBit 库与 CLI 没有 Node/npm/N-API 运行依赖。

当前实际验证为 parser/extensions_test、cmd/main/options_wbtest 和生产 CLI 记录；`tools/lock_resource_management.mbtx --check` 核对三个规范/协议文件。后续 grammar 的固定正反用例必须覆盖 newline/comments/escapes、goals、await cover、for lookahead、AST/pretty/compact、work/rollback，全部通过后才能标为支持。
