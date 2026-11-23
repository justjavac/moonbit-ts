# P2-04.05 综合 class 验收预备输入

这是 P2-04.04 验收期间准备的下一项设计，不是 .05 实现或完成证据；.04 完整验收后才能认领。全目标保持 active。

1. 收集现有 yuku_functions、yuku_class_fields、yuku_class_methods 和 yuku_class_static manifests 的全部 class 相关完整源。按稳定 source/snapshot 路径与 SHA256 去重，保留原 accepted/rejected、diagnostics、source goal、resource profile 和历史 required_task。必须包含 functions manifest 的三个 deferred class 源、class-field-yield、重复 bigint method 注册和 module/export deferred 源；模块项登记 P2-05，不能在 class 阶段伪称已完成。
2. 对目前适用源先记录 native CLI 和非执行 Node 语法检查，明确 Yuku snapshot 中 await/yield/strict 的目标规则差异。成功源比较完整 AST、全部 fields/nullability、UTF8 spans/UTF16 对照、identifier roles、comments 和 source ordering。负例记录完整诊断与恢复范围；只允许有独立规范证据的显式期望差异，保留原 snapshot，不从原源截取成功片段。
3. 扩展独立语法模型生成 class declaration/expression、heritage、fields/methods/accessors/constructors/static blocks、private getter/setter pairs 和 computed keys。组合普通/async/generator函数、arrow、NoIn/+In、super/new.target、strict/参数 islands 和三种 source goals。模型直接计算预期 payload、roles、nullable slots 和字节位置，不能使用产品 parser/printer 生成 oracle。
4. 每个成功生成源先做 exact AST/span/role 检查，再做 pretty/compact × parens × optional tables 的 semantic round trips 与 fixed points。每个非法组合断言所选诊断类别、稳定 source-valid spans、后续 member/statement anchors、budget/owning 生命周期和同步事务回滚。Private declaration table必须在所有公开解析/checkpoint frontier为空；跨类 private references和lexical declaration conflicts由P4实现。
5. 登记 decorator/auto-accessor 等提案的显式 profile、来源与后续工作包。基线 class oracle不把未支持提案默认为标准成功源；完整功能范围继续保留，TS class members由P3负责。
6. 准备成功综合语料，覆盖前述各族和真实 large class/private tables；确认实际 source goal/resource profile、AST census、consumer fields 与打印全链路。先完成完整 native debug/release、旧 fixed/generated oracle回归、完整生成 C/ABI与测量准备，再冻结所有产品、工具、fixtures、executables、C inputs。保存未裁剪原始 timing、六个独立 memory PID、冻结期复验与机器验收；不同语料不能推导相对速度。
7. .05 完成且五个必需 class 子项都有真实 evidence后，才关闭 P2-04 父项，更新 PLAN/IMPLEMENTATION/PROGRESS 的状态。完整 JS、regexp/module、TS、P4 binding/Program、性能 profile与跨系统门禁仍继续各自依赖。
