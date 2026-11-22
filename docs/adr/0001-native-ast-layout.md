# ADR-0001：内联紧凑热记录与独立 span

状态：Accepted。日期：2026-11-21。执行与自检：Codex，按已授权的纯 native 目标。

## 背景

P0-05 的三种相同逻辑 AST 原型证明，typed value union 无每节点分配，大输入遍历较快，但最大 function 负载让普通节点达到 44 B。原始 UInt32 SoA 和交错表示为 24 B 基础字段、复杂负载进入 extras，但每节点多次追加 / 下标检查有可见成本。正式 schema 还需要清晰的字段、flags、列表和 source ownership。

P0-07 补测相同的交错几何布局：用 MoonBit #valtype 的 16 B HotRecord 和 8 B span 数组，每个节点各追加一次，复杂负载和子列表仍是共享 UInt32 extras。

## 决定

正式 Tree 使用 Array[HotNode]、Array[Span]、Array[UInt32] extras。HotNode 是四个 UInt32 的内联值：kind / flags、p0、p1、p2；kind 使用显式稳定 ID，flags 在同一 word 的高 16 位。大型负载进入集中定义的 extras record。

公共 NodeKind / NodeData / Operator 是带类型的 schema，Tree 的访问器集中解释存储；外部 pass 不读取槽位。NodeId 和 Span 使用 native value type，子列表使用 IndexRange。Builder 发布后禁止继续追加，Tree 保留 SourceText；旧 generation 不能解析到新 Tree。

初版单文件容量采用有上限的估计与标准 Array 几何增长，不使用固定 256 节点下限、不默认两倍预留、不自动 shrink。SIMD 初版默认标量，完整 lexer 测量后再启用。

## 候选与后果

| 候选 | 收益 | 代价 |
| --- | --- | --- |
| typed 最大 union 节点数组 | 访问与模式匹配直接；26 / 33 tests 时已验证无每节点分配 | 普通节点承担复杂负载的 44 B 大小 |
| UInt32 SoA / 交错数组 | 24 B 基础字段，负载集中 | 多次追加、下标检查和手工 stride |
| 内联紧凑记录 + span 冷列 | 同样 24 B；构建时两次追加；集中封装槽位 | 需要严格 schema / flags / extras 校验，升级编译器必须复验 native ABI |

P0-07 最终 53,249 节点精确预留对照：compact build 693.75 / 688.95 µs，full 1255.50 / 1276.30 µs；typed full 1363.15 / 1372.75 µs，原始交错 full 1689.55 / 1704.00 µs。compact 与原始交错有相同的 1,556,504 B live payload。详细原始结果：[P0-07 layouts](../evidence/p0-07-layouts.json)。

这些是合成 AST 的局部结果，后续 parse、semantic、printer 和完整类型语料可能改变排名。ABI、27 个独立进程内存样本、正式访问器 / schema 与 45 个 native tests 已通过；[P0-07 证据](../evidence/P0-07.md)。若正式布局稳定回归，保留公共契约并以新 ADR 重开物理决定。
