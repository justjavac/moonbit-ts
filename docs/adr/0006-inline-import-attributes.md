# ADR-0006：静态 import 的紧凑记录与内联属性存在性

状态：Accepted design decision。日期：2026-11-24。实现与实际 native/C/性能验收见[P2-05.02](../evidence/P2-05.02.md)。

## 背景

标准静态 import 需要有序 specifiers、StringLiteral source、可缺失或显式为空的 with 属性。`import 'm'`与`import 'm' with {}`具有不同的可观察语法状态；仅存空数组不能恢复这一区别。P0 已选定 16-byte hot records，P2-05.01 的普通 tuple 解码曾在生成 C 中出现真实分配，新增投影也需要检查 native 物理表示。

## 决定

稳定追加 ImportDeclaration73、ImportDefaultSpecifier74、ImportNamespaceSpecifier75、ImportSpecifier76、ImportAttribute77，并将 schema 递增至18。声明在共享 extras 使用固定五word记录：specifier start/length、source ID、attribute start/length。Hot三个payload槽为记录起点、属性存在位、reserved zero。Default/namespace/name/attribute节点直接存child IDs；Name与Binding使用同一原始token的不同角色节点。

公开ast包拥有`#valtype ImportAttributes`：`Absent`与`Present(IndexRange)`。Builder显式参数默认为Absent；Tree typed projection返回内联值，显式空with为Present(empty)。结构validator检查保留位、范围、clause次序、子节点类型/角色和postorder；parser校验Module最外层许可、binding与UTF-16 canonical属性规则，printer保持存在性并拒绝恢复节点。

语句列表通过参数传递顶层模块许可，其余入口默认关闭。名字与属性查重复用现有token/digest-slot scratch；回退和预算由原checkpoint/work合同覆盖，避免新增持久Context或GrammarFrame字段。源specifier只保留raw与cooked语义，parser不resolve或执行模块。

## 取舍

逐节点对象、独立clause数组会增加持有对象和边；共享record保持hot布局，代价是五word extras及投影检查。使用通用Option[range]易于API表达，但热投影可能产生Some对象；专用valtype让存在性明确且可由C验证，代价是多一个公开类型。相较只存空数组，本方案保留明确的with存在性。所有具体尺寸、直接分配与时间/内存都必须以本项实际C和原生测量为证据；设计不等于零分配或性能已收敛。

关联：[0001](0001-native-ast-layout.md)、[0002](0002-cooked-utf16.md)、[0004](0004-native-parser-contract.md)、[0005](0005-program-source-goals.md)。
