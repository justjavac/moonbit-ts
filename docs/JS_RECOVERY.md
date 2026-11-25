# JS native 恢复与诊断合同

P2-07.02已验收，基线4018272；实际验收见docs/evidence/P2-07.02.md，完整P0～P8 goal active。测量期原文保存在docs/evidence/p2-07-02-measured-contract.md，其SHA对应final-measured-hashes中的本文件记录。

## 恢复根和可用子树

任何parser或lexer Error诊断使发布的Program携带RECOVERED。资源/不支持语言失败仍返回constant-size owning空Program，并携带RECOVERED；真正的空源Program没有此标记。未诊断子树保留原kind/fields/span，Tree.validate仍要求完整结构有效，RECOVERED不能绕过invalid IDs、ranges、flags或postorder校验。

Printer先检查根kind/lang/RECOVERED，再建立输出buffer。诊断根以InvalidPayload拒绝打印，预算失败不会被静默转换为空成功代码；输出限制不合法仍先返回CapacityLimit。独立builder树的恢复子节点沿用各生产式拒绝规则。后续binder/checker的diagnostics和emit策略由对应阶段定义。

## Missing语义和同步token

AST不是标点的CST。缺失的必需表达式、名字或语句用RECOVERED ErrorNode和当前caller token起点的zero-width Span表示；缺失function/class body保留必需的Block/ClassBody shape、空列表及RECOVERED/zero-width Span。缺失delimiter产生ExpectedToken诊断，Text参数保存期望拼写；保持caller-owned逗号、分号、colon、else、closing token等，交调用者消费。消费了非法源码的ErrorNode保存实际非空region。

合法空Program/Block/ClassBody/list、ArrayHole及nullable return/yield/catch等不是缺失错误。判断missing需要结合kind、RECOVERED和span/必需字段，不能仅以span长度或nullable字段作结论；不新增重复的Missing kind或flag。原有SYNTHETIC/RECOVERED及81个kind IDs、Hot16B/Span8B不变。

每条错误路径消费token、退出生产式或返回caller synchronization token；root/block/list仍检查推进。function/class/module/catch/for退出必须恢复strict/await/yield/return/new.target/super/loop/label和shared scratch边界。终止资源失败丢弃未发布Context，旧SourceText/Tree/NodeRef仍有效；全面资源和raw fuzz在.03/.04验收。

## 诊断顺序

排序键依次为byte span.start、span.end、stable Code.id、severity（Error在Warning前）、参数序列。参数Number在Text前，Number按数值，Text使用当前MoonBit String.compare的shortlex UTF-16 code-unit顺序；公共前缀相同时短参数序列在前。完全相同的诊断不可区分，独立错误不因相同位置而被自动删除。

已通过本地moon ide doc确认Array.sort_by不稳定，原来仅span/code比较不足。新比较器直接比较结构化params和severity，不格式化message、不创建排序key数组，保留code/params/schema27的原始值。两个parens模式、collector策略、goals和source revisions必须得到同一规范序列；诊断source spans保持半开byte范围，UTF-16展示仍由LineMap提供。
