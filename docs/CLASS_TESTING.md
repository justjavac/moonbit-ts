# P2-04.05 综合 class 验收

P2-04.05和P2-04父项已完成，真实源码、命令、失败历史、完整C与性能证据见[evidence/P2-04.05.md](evidence/P2-04.05.md)。677 native debug/release、16命令、20完整源接受/拒绝与完整成功AST/roles、136080独立生成checks/68040semantic往返、恢复/预算/事务、101 C定义、6000 raw samples、六PID和467测量期unchanged inputs全部通过。下列原设计作为验收方法保留；module/regexp/TS/P4与跨系统仍按原goal继续。

1. 收集现有 yuku_functions、yuku_class_fields、yuku_class_methods 和 yuku_class_static manifests 的全部 class 相关完整源。按稳定 source/snapshot 路径与 SHA256 去重，保留原 accepted/rejected、diagnostics、source goal、resource profile 和历史 required_task。必须包含 functions manifest 的三个 deferred class 源、class-field-yield、重复 bigint method 注册和 module/export deferred 源；模块项登记 P2-05，不能在 class 阶段伪称已完成。
2. 对目前适用源先记录 native CLI 和非执行 Node 语法检查，明确 Yuku snapshot 中 await/yield/strict 的目标规则差异。成功源比较完整 AST、全部 fields/nullability、UTF8 spans/UTF16 对照、identifier roles、comments 和 source ordering。负例记录完整诊断与恢复范围；只允许有独立规范证据的显式期望差异，保留原 snapshot，不从原源截取成功片段。
3. 扩展独立语法模型生成 class declaration/expression、heritage、fields/methods/accessors/constructors/static blocks、private getter/setter pairs 和 computed keys。组合普通/async/generator函数、arrow、NoIn/+In、super/new.target、strict/参数 islands 和三种 source goals。模型直接计算预期 payload、roles、nullable slots 和字节位置，不能使用产品 parser/printer 生成 oracle。
4. 每个成功生成源先做 exact AST/span/role 检查，再做 pretty/compact × parens × optional tables 的 semantic round trips 与 fixed points。每个非法组合断言所选诊断类别、稳定 source-valid spans、后续 member/statement anchors、budget/owning 生命周期和同步事务回滚。Private declaration table必须在所有公开解析/checkpoint frontier为空；跨类 private references和lexical declaration conflicts由P4实现。
5. 登记 decorator/auto-accessor 等提案的显式 profile、来源与后续工作包。基线 class oracle不把未支持提案默认为标准成功源；完整功能范围继续保留，TS class members由P3负责。
6. 准备成功综合语料，覆盖前述各族和真实 large class/private tables；确认实际 source goal/resource profile、AST census、consumer fields 与打印全链路。先完成完整 native debug/release、旧 fixed/generated oracle回归、完整生成 C/ABI与测量准备，再冻结所有产品、工具、fixtures、executables、C inputs。保存未裁剪原始 timing、六个独立 memory PID、冻结期复验与机器验收；不同语料不能推导相对速度。
7. .05 完成且五个必需 class 子项都有真实 evidence后，才关闭 P2-04 父项，更新 PLAN/IMPLEMENTATION/PROGRESS 的状态。完整 JS、regexp/module、TS、P4 binding/Program、性能 profile与跨系统门禁仍继续各自依赖。

实际发现并修复了async方法prefix换行注释的打印语义回归；保留1-test真实失败、修复后192 fixed points和80/80 codegen tests。10负源×8policy精确匹配code/span/severity/params并验证全节点source范围，yield/binding的5处明确ErrorNode投影加static await原整树，共24次完整本地恢复树；其他上游恢复差异有完整记录，未伪称整树相同。Node v24.1.0与Yuku/Bun在escaped get/set跨行原源上有明确差异，Bun只作非执行transpilation参考。

全部旧field/method/static/functions注册保留：55 Git文件/11历史注册、三份原functions deferred class源及双bigint注册都有实际全字节核对。剩余7个完整源明确属于module/export、binding conflicts、auto-accessor/decorator proposals和TS overloads；后续阶段仍须验收，不能计入当前成功class源。下一个实施入口见[SOURCE_GOALS.md](SOURCE_GOALS.md)。
