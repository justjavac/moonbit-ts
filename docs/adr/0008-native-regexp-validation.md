# ADR-0008：直接验证原生源区间中的 regexp grammar

状态：Accepted design decision。日期：2026-11-25。归属：P2-06.01；native输入/预算及ordinary grammar已通过P2-06.01/.02的实际source/test/C/成本验收，按IMPLEMENTATION单执行者自检接受表示方向。完整pattern grammar及parser接入继续.03～.07，不能从ADR状态推断这些能力已完成。

## 背景

现有lexer只负责literal边界、原始UTF-8与flags，parser的RegExpLiteral保存pattern Span及UInt32 mask。完整ECMA regexp grammar还需要legacy/u/v、captures、前向references、Unicode属性和v字符串集合的接受/拒绝规则。产品为纯MoonBit native，解析结果已经直接共享原生源和AST；正则验证需要沿用这一数据路径。

## 拟采用的决定

由公开regexp包持有validator输入/结果类型，读取同一个owning SourceText的pattern Span。内部采用标量reader、有限深度的显式栈、capture/name/reference紧凑记录和整数索引。grammar的legacy UTF-16单位与u/v code-point语义独立于外部UTF-8坐标。名字按decoded scalar比较，固定Unicode17事实；属性只接受规范登记的精确别名。

先完成收费的capture/name预扫描，再校验完整grammar。名称/分支/reference处理也计入预算，停止时保留已消耗work。parser消费验证状态、结构化诊断和实际work；现有RegExpLiteral表示继续保存原始pattern与flags。后续产品若需要正则IR，应另行定义拥有该IR的责任与证据。

匹配引擎可作独立compile-only参考，其版本和支持差异单独记录。产品中的语法验证由MoonBit实现，不执行pattern。输入、诊断和预算合同先通过当前native工具链检查，.02～.07完成grammar/恢复/原生基准后再评估实际成本。

## 取舍与后果

源区间与紧凑状态避免为每个字符构建通用AST或先复制完整pattern；诊断可以直接回指原始byte位置。两个扫描pass会增加读取与收费成本，名字冲突及互斥alternative需要专门的不变量和压力测试。u/v与Annex B规则复杂，必须通过锁定规范、独立完整源与生成期望核对。

候选的正则专用IR能方便后续分析，但当前消费者只需要语法验证，其额外存储缺少产品需求。将整个pattern转换为String会简化部分UTF-16读取，却增加全量转换与坐标映射；本方案采用明确reader状态处理code-unit/code-point差异。这些是待验证的实现选择，不能据此宣称零分配或速度收益。

## 验收与关联

P2-06.01需固定完整来源、公共API、坐标、flags、budget及oracle合同；P2-06.02～.07覆盖完整grammar、接入及native/C/生命周期性能证据。测量前冻结源、工具、输入、C和可执行文件，结束后逐项复验。

关联：[REGEXP_DESIGN_DRAFT.md](../REGEXP_DESIGN_DRAFT.md)、[ADR-0002](0002-cooked-utf16.md)、[ADR-0003](0003-native-lexer-policy.md)、[ADR-0004](0004-native-parser-contract.md)。实际状态仍以PROGRESS及原始证据为准。
