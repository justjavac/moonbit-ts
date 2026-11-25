# RegExp Unicode 属性与精确别名

状态：P2-06.04 DONE。808项debug/release测试、23项native检查、51,101项独立规范矩阵、30个完整C定义与ABI/生命周期、33,600原始样本、32独立PID和748输入SHA均通过；112组分位数与7,200交错plain样本复算完成。[完整证据](evidence/P2-06.04.md)。v sets/strings已在.05验收，完整validator/parser接入继续.06/.07。

## 属性语法

基线为ECMA-262 2025表69/70/71与Unicode 17.0.0完整原件。GC允许General_Category/gc，Script允许Script/sc，Script_Extensions允许Script_Extensions/scx；GC的80种值拼写和Script的346种值拼写来自固定PropertyValueAliases全部对应行。SCX使用同一Script值词汇。binary仅允许表70的98种名字或别名。

在u/v模式下，`\p{L}`、`\P{gc=Uppercase_Letter}`、`\p{sc=Grek}`、`\P{scx=Latin}`、`\p{ASCII}`合法。lone形式只允许GC value与binary名字/别名；`\p{Greek}`与`\p{Alphabetic=Yes}`非法。精确拼写包含大小写和下划线，不接受loose matching、额外空白、连字符、Is前缀或名称/值中的Unicode escape。

Legacy中的p/P是identity escape，继续应用Annex B grammar。u classes中的property escape是集合，可以做union或negation，不能作为range端点。.04验收时正p strings与v classes分别处于UnsupportedProperty/UnsupportedUnicodeSet；.05源码现已实现这些规则，当前验收状态见[REGEXP_SETS.md](REGEXP_SETS.md)。正p strings在v允许，u拒绝，负P strings在u/v拒绝；完整regexp仍按.05～.07完成验收。

InvalidProperty的半开UTF-8 byte span始于反斜杠，止于首个不符合property grammar的字符之前，或完整被拒绝的escape末端。诊断仍引用原SourceText及generation；budget检查、坏源UTF-8优先级与旧版本owning合同不变。

## 数据与原生成本

生成器生成537个唯一拼写，共用3,888字节ASCII池。记录保存offset、length和role bit，按shortlex排列：先byte长度，再精确ASCII字节。查询通过原始source span收费二分查找，不为每次查询创建String或Map。

实际C将PropertyAlias展开为三个32位字段；实际编译ABI断言确认12字节。ReadOnlyArray为连续537条scalar记录，启动时创建一次，payload为6,444字节；生成C还有记录globals。ASCII池使用静态byte literal，物理literal含末尾NUL，storage为3,889字节。只读API不等于整个表都在只读data segment，也不表示validator或诊断零分配。完整C与OS内存采样分别验证查询、构造和释放。

短别名、长别名、全部3,444个正负属性atoms、末尾InvalidProperty各保存真实fixture。输入构造和calibration在计时外，core与observe/release分开测；另使用.03保留EXE和当前EXE对相同plain fixtures测量。必须同时报告bytes、work、median/p95/p99及所有raw samples，不能把不同grammar的吞吐直接当作优化倍数。

## 参考引擎边界

当前Node 24.1.0/V8 13.6使用Unicode 16.0，Unicode17新增的四个script及其八个名字/别名通过独立compile-only探测记录缺失。这不改变固定Unicode17的native预期。

另有两类实测差异：V8拒绝UCD明确列出的Hrkt/Katakana_Or_Hiragana；ECMA 22.2.1.1和22.2.2.9.8要求支持表69各属性在PropertyValueAliases中的全部值及别名，因此本项目接受。V8接受WSpace；ECMA表70列出White_Space和space，没有WSpace，因此本项目拒绝该额外别名。oracle保存完整表格、规范段落、UCD行及逐项VM结果；51,101项中50,860项VM一致、241项有精确来源解释、零未解释差异。

参考仅执行new RegExp编译检查，不参与native产品运行，不提供matching吞吐，也不生成产品期待。
