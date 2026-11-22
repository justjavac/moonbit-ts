# ADR-0004：共享操作符定义、紧凑表达式与有界原生 parser

状态：Accepted（设计合同；实际 AST v2 / grammar / C ABI 由 P2 子任务分别验收）。日期：2026-11-21。

## 背景

P0 的 AST Operator 只有五项、绑定力采用 1～3；完整 lexer 已登记其余操作符和 1～17 的语法绑定力。继续分别手写 parser、AST 和 printer 表会造成接受结果、结合性和输出括号漂移。P0-07 已实测选择 16 B HotNode + 8 B Span + UInt32 extras，P1 也已验证 owning source、词法事务、UTF-16 值与原生费用边界。

完整 JS primary 包含函数、arrow、class 与 methods，而这些又需要 statement/body parser。按工作包分别推进必须明确接入点，保证依赖无环，并在 G2 对全部路径联调。推测还需要同步 AST/scanner/context 表，不能通过复位工作计数绕过预算。

## 决策

采用 schema/ast.operators.tsv 作为 AST operator 的稳定 ID、位置、拼写、绑定力与结合性来源，关联既有 lexer.tokens.tsv。P2 登记 50 个 JS operator positions；保留 Add/Subtract/Multiply/Divide/Assign 的 ID 1～5。binary、logical、assignment、unary、update 分别校验，`+/-` 的 unary 位置使用独立变体和 prefix 绑定力；await/yield、sequence、conditional 与 TS as/satisfies 由自身 grammar/节点负责。

P2-01.02 从上述定义生成 AST metadata 与 token adapters，统一迁移现有 parser/printer 的绑定力，扩展 typed projections / builder / source-order traversal。HotNode 继续只有 kind_flags 和三个 UInt32 payload words，Span 仍是独立冷列；常见节点内联存储，template/function 等复杂记录引用 extras。Schema v2 接口变更由生成 mbti 和实际 native tests 明确验收，新的物理/临时表示必须检查生成 C。

Parser 使用递归下降处理 statements，绑定力处理 expressions；`Parsed` 是 value record，使用 UInt32 facts 表示目标类别、分组、unary/power、nullish/logical、optional chain 和 cover 状态。接受结果必须独立于 preserve_parens，必要边界保存在 facts / ChainExpression 中。Source 保持 owning UTF-8 bytes，literal/identifier 解码按需；默认不构建 LineMap、token table或 cooked Store。

推测保存 scanner checkpoint、未发布 AST buffer 长度、context frames、diagnostic/scratch 有效长度；失败同步恢复，成功只结束事务。Work 与唯一 nonce 单调，不因 rollback 复位。拒绝缓存包含 offset、lexical goal、Lang/source_type 和相关 context，不只使用位置。显式深度、节点/extras、推测工作和 scratch 预算由 P2-03 / P2-07 落实；OOM 继续遵循原生 runtime。

表达式核心在 P2-01，函数/arrow/object methods 在 P2-03，class 在 P2-04，完整 regexp pattern 在 P2-06。G2 必须关闭全部接入点和交叉矩阵。新增规范/提案按 PLAN 的固定版本和显式开关登记。

## 备选与后果

分别维护多套 operator 表最容易快速添加分支，但后续括号、赋值目标和模式一致性需要重复人工核对。将 lexical TokenKind 直接作为 AST Operator 会把语法位置、词汇 ID 与 AST schema 耦合，而且形成现有 ast→lexer→ast 的包依赖环。共享源定义和生成 adapters 保留单一规则来源及公共 AST 类型归属，增加的成本是生成器、来源/位置校验与接口迁移测试。

扁平 storage 和 value facts 延续已测得的原生布局，复杂 grammar 的 transient enum、extras 与事务仍可能带来实际分配/容量成本；P2 的新 C/性能检查负责验证，不沿用 P0/P1 的数字宣称新语法已达到性能目标。渐进 grammar 接入能保留每个阶段可检查的实现，G2 仍承担完整范围验收。

## 实施与依据

[PARSER.md](../PARSER.md) 定义 v2 字段、上下文、参考 fixtures 和验收；IMPLEMENTATION.md 登记 47 个必需子项。verify_parser_contract.mbtx 实际校验来源/位置/旧 IDs，lock_parser_fixtures.mbtx 固定 Git blob / snapshots / MIT / SHA256。

沿用 [ADR-0001](0001-native-ast-layout.md)、[ADR-0002](0002-cooked-utf16.md) 和 [ADR-0003](0003-native-lexer-policy.md)。Yuku 参考固定为 f215d1f25322751162ec46219dfde5c7314396c4，其 ast.zig 的 typed nodes、indices、source-order children 和 parser/syntax 布局用于核对思想；ECMA-262 2025 与 TS 6.0.3 继续作为规则边界。
