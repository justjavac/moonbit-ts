# ADR-0007：export 的共享记录与内联可选节点

状态：Accepted。日期：2026-11-24。对应任务：P2-05.03。完整schema/grammar/roles、738native双模式tests、三C单元/176定义、6000未裁剪samples/六distinct PID/660测量期不变指纹及最终机器审核通过；原件见[P2-05.03](../evidence/P2-05.03.md)。接受该实际表示，不宣称其相对Option[NodeId]或不同语料的性能收益。

## 背景

完整静态 export 同时需要 declaration/clause forms、nullable source 和 namespace name、顺序列表与明确的 attributes 存在性。P0 采用16B hot记录、8B span与共享extras；P2-05.02已经实际核对12B内联ImportAttributes及无直接malloc的import投影。新增 export 不应为可选字段和每条clause引入大量独立持有对象。

## 备选与决定

逐节点对象和独立列表易于组合，但增加对象、指针追踪和释放工作。通用Option[NodeId]符合现有nullable API，既有Yield等字段在锁定native C中已经使用int64 scalar（P2-03.04证据）；不能笼统把所有Some都视为堆对象。具体NodeSlot提供明确的AST缺失边标签与稳定public匹配接口，本项没有把它与等价Option[NodeId]做性能对照，也不声称其尺寸或延迟更优。

公共ast已拥有`#valtype NodeSlot`的Absent/Present(NodeId)，与内联ImportAttributes组合。ExportNamedDeclaration用六word共享记录，ExportAllDeclaration用四word；default/specifier直接ID。三份生产C assertions已确认NodeSlot8B、ImportAttributes12B、Hot16B/Span8B/IndexRange8B/NodeData48B及既有frame/checkpoint/Context尺寸，完整176函数与补齐分支见p2-05-03-c-audit-final2.json。合法child0通过NULL_NODE缺失值区分。

Parser 使用已有 token/extras scratch，在是否存在 from 确定后建立 local 的正确角色，保持所有 checkpoint 前缀不变。Builder与validator核对 coupled fields 和角色；printer、consumer与reference adapter共享这些值字段。无需新增持久parser frame或跨 JS 传输层。

原始CLI C实际显示：省略部分named-builder default参数导致Option[NodeSlot]和Option[ImportAttributes]的generic Some临时对象；完整原函数与C SHA256见p2-05-03-before-optional.json。Parser显式传齐所有default参数后，第二次CLI release生成C不再包含该wrapper。最终三C单元将逐函数核对这种call-site传参和inline projection，不把类型定义本身的存在当作分配证据，也不从静态修复推导性能收益。

## 后果与接受条件

共享记录增加 extras 投影与范围检查；具体 NodeSlot 增加一个公开类型和对应匹配分支。代价须与减少 Some 对象和独立数组的原生证据一起评估，不能只由静态函数没有直接malloc宣称完整调用链零分配。

上述接受条件已通过，测量结束后660指纹逐项不变，随后才更新本ADR与进度。实际large exports core off/on33.4903/38.23705ms、complete79.56455/85.43735ms；off complete两轮259.509/72.5128ms及显著tails、Private释放残留继续P8。所有原始失败、generic optional wrapper代码、collector遗漏和修正均保留；不由静态函数或池化median推导稳定速度/零分配。关联：[0001](0001-native-ast-layout.md)、[0004](0004-native-parser-contract.md)、[0005](0005-program-source-goals.md)、[0006](0006-inline-import-attributes.md)。
