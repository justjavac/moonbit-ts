# Ordinary RegExp native validator

P2-06.02 DONE；794双模式native测试、315固定矩阵/263必需VM对照、16完整C定义、3600raw samples及29测量期SHA复验已通过，见[evidence](evidence/P2-06.02.md)。入口为公开regexp包的`validate`及根包`validate_regexp`，公开类型与方法已由`moon info`生成；literal parser接入属于.07。

## 已实现的规则

| 责任 | 行为 |
| --- | --- |
| Pattern / Alternative / Term | 空分支、嵌套分支、普通字符、`.`、量词前后的合法位置 |
| Groups / assertions | 普通/非捕获组、正负lookahead/lookbehind、anchors和word boundaries；Legacy可量化lookahead，u/v拒绝，lookbehind始终不可量化 |
| Numeric references | source预扫描所得完整capture总数支持前向引用；u/v超范围拒绝，Legacy按Annex B退回octal/identity，不丢弃探测收费 |
| Legacy/u classes | 空/否定类、首尾dash、完整range、control/class escapes；u拒绝set作range端点，Legacy采用Annex B规则 |
| Character values | Legacy raw非BMP读两个UTF-16 units；u/v读一个code point；固定surrogate escapes在u/v按规范成对合并，lone surrogate escape本身有效 |
| Escapes | control、hex、Unicode fixed/code-point、octal/decimal与identity模式政策；u/v拒绝malformed或普通identity escape |
| Quantifiers | greedy/lazy、有限/开放上界；去前导零后比较decimal长度与字节，覆盖超Int32/UInt64的MV，拒绝反向界而不展开重复 |

命名组/引用和modifier groups已在.03验收；完整native性能与生命周期证据见[命名规则](REGEXP_CAPTURES.md)。Unicode properties和v classes已分别由.04/.05验收；.06源码移除临时Unsupported及四个占位诊断，公开结果统一为Valid/Invalid/Limited，完整oracle复核见[P2-06.06](evidence/P2-06.06.md)。parser literal接入和恢复继续.07。

## 坐标、预算和存储

输入仍为同一owning SourceText中的半开UTF-8 Span。source/UTF8/capture预扫描先于grammar；bad source byte的错误回指原始范围，合法escape中的surrogate值不当作坏UTF8。文件ID、generation及原始view由结果保留。空pattern可在零work/depth/capture限额下合法返回，负限额是调用错误。

每个读取pass、pending unit、lookahead、栈动作、capture登记和decimal比较均收费；探测失败的工作不回滚。进入group/class前检查容量，正常退出收费，错误退出直接释放工作区。group stack为显式Array[GroupFrame]，5000层输入受depth限额停止；C grammar无自身递归调用。Limited保存实际成功收费和已完成capture登记，peak_depth记录已成功进入的最大逻辑深度。

P2-06.02测量时的native C经MSVC编译断言：Input24 B、Budget24 B、GroupFrame8 B、Character8 B、Diagnostic12 B、Engine88 B、Validation56 B。.03增加分支身份后Frame/Engine改变，当前值与原件另见[命名规则](REGEXP_CAPTURES.md)。group数组buffer是连续GroupFrame值，source view和预算也存为内联记录。引擎/结果/数组及错误路径仍有真实堆对象；这些sizeof不含runtime header或backing buffer，不能推出零分配。

## 验证口径

固定测试覆盖模式分歧、forward refs、surrogate/raw单位范围、UTF8源责任、旧revision、资源停止与negative limits。完整65536 hex byte端点对在Legacy/u共131072次观察，期待由数值范围关系独立定义；128种孤立非法非ASCII byte在三模式共384次观察。

固定独立矩阵315项全部native匹配。263项与Node24.1.0/V8 13.6.233.10的compile-only `new RegExp`匹配；40项暂留能力和12项超大decimal MV独立记录VM观察，不用VM输出来生成native期待。v class探针在本项不预设语义期待，待.05固定完整规则。

性能驱动`bench/regexp_basic_main`把源生成/UTF8转换及输入构造放在计时外，分别测完整结果构造和validation/观察/释放。Legacy/u共用同一普通class语料，v使用已支持的class-free语料；三模式、三大小和两轮分别保留原始samples与median/p95/p99。该测量属于grammar验证，完整literal parser及其恢复/生命周期在.07测量；matching和跨系统性能不在本项结论内。
