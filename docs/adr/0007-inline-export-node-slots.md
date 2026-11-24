# ADR-0007：export 的共享记录与内联可选节点

状态：Proposed。日期：2026-11-24。对应任务：P2-05.03。本项设计输入见 [EXPORTS](../EXPORTS.md)，实际实现和 C/时间/内存验收尚未产生。

## 背景

完整静态 export 同时需要 declaration/clause forms、nullable source 和 namespace name、顺序列表与明确的 attributes 存在性。P0 采用16B hot记录、8B span与共享extras；P2-05.02已经实际核对12B内联ImportAttributes及无直接malloc的import投影。新增 export 不应为可选字段和每条clause引入大量独立持有对象。

## 备选与决定

逐节点对象和独立列表易于组合，但增加对象、指针追踪和释放工作。通用 Option[NodeId] 符合现有 nullable API，但 present 在当前 native 路径可能构造 Some 对象；既有字段仍保留现行接口，新 export 可以用具体值类型表示缺失。

拟由公共 ast 包拥有 `#valtype NodeSlot` 的 Absent/Present(NodeId)，与内联 ImportAttributes 组合。ExportNamedDeclaration 使用六word共享记录，ExportAllDeclaration 使用四word记录；default/specifier保存直接ID。目标保持现有16B热记录和48B NodeData，具体 NodeSlot/投影返回值尺寸与分配以本项真实生成C为准。合法 child0 通过 NULL_NODE 缺失值区分。

Parser 使用已有 token/extras scratch，在是否存在 from 确定后建立 local 的正确角色，保持所有 checkpoint 前缀不变。Builder与validator核对 coupled fields 和角色；printer、consumer与reference adapter共享这些值字段。无需新增持久parser frame或跨 JS 传输层。

## 后果与接受条件

共享记录增加 extras 投影与范围检查；具体 NodeSlot 增加一个公开类型和对应匹配分支。代价须与减少 Some 对象和独立数组的原生证据一起评估，不能只由静态函数没有直接malloc宣称完整调用链零分配。

在 schema/稳定IDs、完整 grammar/roles/nullability/source-order、全部 public builders/validator、pretty/compact/recovery/transactions、实际C/ABI及时间/内存证据通过后接受本决定。若 native 表示不符合目标，保留本记录并记录新的取舍与实测，不隐去失败。关联：[0001](0001-native-ast-layout.md)、[0004](0004-native-parser-contract.md)、[0005](0005-program-source-goals.md)、[0006](0006-inline-import-attributes.md)。
