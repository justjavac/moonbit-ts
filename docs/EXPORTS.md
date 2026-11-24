# 静态 export 实施合同

状态：下一项设计输入，P2-05.03 尚未开始实现；依赖 P2-05.02 完成最终验收。这里定义完整交付和待验证的布局，不作为源码或功能通过证据。规范范围继承 PLAN 的 ECMAScript 2025，TypeScript 与提案按已登记的后续阶段实施。

## 语法和上下文

覆盖 `export var/let/const`、完整 binding patterns 与 initializer，普通/async/generator/async generator function declarations、class declarations，`export default` 的 AssignmentExpression 和 named/anonymous function/class declarations，以及 named/local、named reexport、star、namespace reexport、空列表、trailing comma、IdentifierName/string ModuleExportName 和标准 `with` attributes。

只允许 Module 最外层语句列表显式传入的许可。Script/CommonJs、block/function/arrow/method/static block 和所有单条语句位置均须诊断并保留恢复后的语句。Module source、顶层 Await、strict、NoIn、function/class headers、private/super 和局部参数规则继承既有合同，不增加持久 Context/frame 字段。

`export default function/class` 在 AST 中仍为 declaration，只有 Default production 允许匿名名称；普通 `export function/class` 仍要求名称。`export default async` 与 `function` 之间的换行按 ASI/AsyncFunctionDeclaration 的具体位置区分；`default` 与 `async` 之间可以换行，须同时用固定规范、完整上游源和独立 engine 实际检查。Parenthesized function/class expressions 保留 expression 身份，不能打印成 default declaration。表达式 default 使用 AssignmentExpression precedence，逗号 expression 必须保留必要分组。

Named clauses 的 local 在无 `from` 时是 IdentifierReference，有 `from` 时是 IdentifierName/StringLiteral；exported 始终是 IdentifierName/StringLiteral。字符串 ModuleExportName 为 well-formed Unicode，source/attribute 字符串值仍保留完整 UTF-16 units，包括允许的孤立单位。结构关键词 `as/from/default` 不接受转义伪装；escaped IdentifierName 根据具体角色核对。标准 attributes 只跟在带 source 的 reexport 后，沿用 canonical duplicate-key、存在性、恢复和预算规则。

跨声明的重复导出名、未声明 local export、import/redeclaration 与引用绑定属于 IMPLEMENTATION 登记的 P4；完整源保留并登记其依赖。该划分不删除最终语言要求；P2-05.03 验收 AST、grammar 与本项局部规则，后续作用域验收须关闭这些义务。

## 紧凑布局输入

拟在 schema19 追加四个稳定 kind：ExportNamedDeclaration78、ExportDefaultDeclaration79、ExportAllDeclaration80、ExportSpecifier81，保留既有1～77 IDs。实际尺寸须在实现后用生成 C 和 ABI assertions 核对，不能由设计推导零分配。

| 节点 | typed fields | 存储方案 |
| --- | --- | --- |
| ExportNamedDeclaration | optional declaration、specifier range、optional source、ImportAttributes | 共享六word记录；hot记录起点、attribute presence、reserved zero |
| ExportDefaultDeclaration | declaration/expression ID | 一个直接hot ID，其他槽为零 |
| ExportAllDeclaration | optional exported name、required source、ImportAttributes | 共享四word记录；hot记录起点、attribute presence、reserved zero |
| ExportSpecifier | local ID、exported ID | 两个直接hot IDs，保留槽为零 |

新增可选节点使用 ast 拥有的 `#valtype NodeSlot { Absent; Present(NodeId) }` 候选接口，避免热投影为每个 present source/name 制造通用 Some 对象。NULL_NODE 仅作为共享记录的缺失值；合法 NodeId0 仍可作为 source/name/declaration。拟复用既有内联 ImportAttributes，明确区分缺失和显式 `with {}`。其取舍见 [ADR-0007](adr/0007-inline-export-node-slots.md)。

Builder、typed projection、child_count/child_at、树验证、完整 consumer、reference adapter 和两个 printer 模式一起接入。Named declaration form 与 clause form 的可选字段相互约束；attributes 要求 source，direct declaration 要求空 specifier range 且无 source/attributes。结构验证检查角色、kind、保留位、范围、postorder、合法 child0 和显式 recovery；grammar 不在 builder 做文件 resolve。

Local token 先保存在共享 token scratch，等 `from` 是否存在确定后再建立正确角色的 local node/specifier。避免重新扫描 token、先制造废弃 Name 节点、修改既有 checkpoint 前缀或新增独立 clause 数组。Source-order traversal 由列表和 child fields 定义，物理 NodeId 顺序只要求 postorder。

## 打印、恢复和验收

Pretty/compact 保留全部 payload、角色、source/attribute presence、必要分组与注释源顺序。Function/class default declaration 不凭空增加 EmptyStatement；expression default 需要自己的分号。Prefix 注释不能把 async/function 拆成不同 grammar，不能吞掉后续声明。无 source 的 local clause 不输出 `from`；star/namespace 和字符串导出名保留原始字节。

从 Yuku f215d1f25322751162ec46219dfde5c7314396c4 锁完整源、snapshot、module parser 和许可证，包含 export-default-async-linebreak 等完整输入；混合 TS/proposal/binding 源登记后续依赖，不切片冒充完整源通过。先运行本地完整失败基线，再做固定 reference、独立 grammar 模型与期望变异自检、独立 engine syntax-only、所有 source goals/可选表策略、完整字段/roles/raw/cooked/byte spans、两模式语义往返与 fixed points。

非法位置、缺失 source/name/separator/closing token、局部 errors、NoIn/frame islands、attributes canonical table、budget stop、旧 owner 与 synchronized rollback 都须实际检查。最终执行完整 native debug/release、当前生成 C/ABI、成功 export 语料的6000个未裁剪样本和六个独立内存 PID；测量前冻结，结束后复验，再更新 PROGRESS。父 P2-05 仍需 .04/.05 与后续模块联调验收。
