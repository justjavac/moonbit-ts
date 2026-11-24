# ADR-0009：regexp canonical names 与互斥分支索引

状态：Proposed。日期：2026-11-25。归属：P2-06.03；P2-06.02验收期间准备的设计输入，尚未实现或测量本决定。

## 背景

ECMA-262 2025 22.2.1.4的MightBothParticipate只询问两个GroupSpecifier是否位于某个Disjunction的不同alternatives。名字按完整decoded Unicode scalar值相等，无NFC归一化；前向named references需等待整个pattern的声明事实。普通native validator已经读取同一SourceText/Span，使用显式group stack和收费reader，消费者只需要语法决定、诊断与统计。

## 考虑的选择

| 选择 | 收益 | 成本 |
| --- | --- | --- |
| Pattern String及完整regexp AST | 直接使用树的ancestor关系 | 全文转换、额外节点和坐标映射；当前消费者未要求IR |
| Compact branch paths及同名capture逐对检查 | 接近规范定义，适合作为独立测试oracle | 一个合法名字在大量互斥分支中出现时为二次比较 |
| 每group/alternative维护possible-name集合 | union/concatenation规则直观 | 嵌套集合传播与map存储，需要另行评估复制和合并成本 |
| Canonical scalar pool、branch paths及每同名组的partition trie | 独立名字只做驻留；互斥重复可沿稀疏分支索引插入 | trie扩展、祖先与生命周期不变量更复杂，需要逐对oracle证明 |

## 拟采用的决定

采用第四种表示。NameStore仅在预扫描发现命名特性时开启；名字读取使用Unicode scalar模型，escape始终按GroupName的Unicode规则解析，即使pattern是Legacy。固定Unicode17 lexer的identifier_start/continue事实判断角色，保留原始byte Span和独立ScalarPool范围。Hash仅筛选候选，完整scalar比较处理碰撞；reference和声明使用同一个canonical NameId。

Alternative记录保存owner-disjunction、parent-alternative、branch和depth整数；capture-name保存当前path ID，避免复制每个名字的完整ancestor链。首个同名capture仅为leaf。同一名字出现第二次时，按两path的公共disjunction与alternative建立partition node；后续capture沿其对应branch插入，新branch与已有其它branch互斥。若新path在当前partition之外，按更外层公共disjunction扩展root；若存在可共同参与的leaf则拒绝。插入使用循环而非C递归。

Canonical NameId的root未登记capture时表示reference-only名字，整个grammar完成后检查pending references。所有scalar、hash候选比较、path/partition注册、ancestor走访与reference检查收费，停止时不回滚已消耗work。trie只为实际重复名字增加节点；frames和索引的物理大小在native C验收，本文未声称ABI或速度收益。

## 后果与验收

普通无命名pattern沿已有路径执行；命名特性增加canonical pool、capture/path记录及稀疏索引的存储。复杂表示需以独立逐对MightBothParticipate模型验证，包括祖先/后代、嵌套serial、同层/外层alternatives、重复量词和lookaround。所有group属于结构语法，量词为零或matching条件不删除静态名字义务。

P2-06.03还须覆盖forward/escaped/canonical references、强制hash碰撞、NFC-distinct名字、raw非BMP/Unicode escapes/非法surrogate名、Legacy class里的k身份规则、完整i/m/s modifier grammar，以及预算、owning、真实native/C/性能。VM版本和duplicate-name/modifier支持单独探测；设计文档不替代这些实际验收。

关联：[ADR-0008](0008-native-regexp-validation.md)、[REGEXP.md](../REGEXP.md)、[REGEXP_BASIC.md](../REGEXP_BASIC.md)、[规范原件](../../third_party/regexp/spec/ecma262-2025.html)。
