# 原生 JavaScript class fields

P2-04.02 的字段合同；实际验收与未完成项见 [进度](../PROGRESS.md) 和 [证据](evidence/P2-04.02.md)。

## 语法与 AST

支持 declaration/expression 中的 public、private、computed、String、Numeric、BigInt 字段、可省略 initializer、static modifier 和字段 ASI。`static;`、`static=1` 是实例字段；`static name`、`static #name`、`static [expr]` 是静态字段，static 与键之间允许换行。`async`、`get`、`set`、`accessor` 可以是普通字段名；方法前缀和 auto-accessor 提案仍有显式诊断，按后续依赖实施。

AST schema v14 追加 PropertyDefinition70，保留 1～69 的 IDs。公共 `Builder::property_definition(key, value, span, computed?, is_static?, flags?)` 构造字段。`Tree::data` 返回 `PropertyDefinition(key, value?, computed, is_static)`，子边按 key、非空 value 排列，ClassBody 保留成员源顺序。非计算标识符键是 Name，computed key 与 initializer 内的标识符表达式是 Reference。私有键保留原始拼写及源位置，完整 private 环境和跨作用域引用绑定按 P2-04.04 / P4 实施。

HotNode 的 p0 是 key ID，p1 是 value ID 或 NULL_NODE，p2 的 bit0/bit1 分别表示 computed/static。字段不分配 extras 记录，类成员列表共享 extras 表。Builder 在写入前检查来源范围、节点 IDs、键类别、flags、容量；读取和 Tree validation 拒绝未定义位与非法/前向边。实际 C ABI 以本项编译断言为准。

## 键与 initializer 的上下文

计算键继承 caller 的 Await/Yield、new.target、super 和 parameter 上下文，以 AssignmentExpression/+In 解析。class 和所有成员在严格代码中。initializer 使用独立标量 GrammarFrame：Await/Yield=false，in_parameters=false，new.target=true，super property=true，super call=false；loop/switch/label 许可从新边界开始。结束和预算停止路径恢复原 caller 与临时列表长度。

在 Script/CommonJs 中，initializer 的 `await` 可作为普通 Identifier；在 Module 中仍受模块 IdentifierReference 的保留字约束。异步箭头/函数可以在自己的 body 使用 AwaitExpression，generator function 可以使用 YieldExpression。普通箭头继承 initializer 的 new.target、super property 和 arguments 限制；普通函数和对象方法拥有自己的 arguments 边界。

initializer 中的 `arguments` Reference、escaped reference、shorthand、computed object key 和 lexical arrow body 被诊断为 InvalidFieldArguments1052。属性名、member name、普通函数或方法自身 body 不属于该限制。非计算 constructor 字段、private #constructor、静态 public prototype 字段被诊断为 InvalidClassField1051；computed `['constructor']` 和 static private #prototype 可用。此处是局部语法规则，完整 private 重名/引用/作用域检查在后续任务。

普通 cover 变成 arrow parameters 后会再次检查 class heritage 与 computed keys 的 Await/Yield expression islands；field initializer 和内部函数 body 按自己的边界检查。GrammarFrame 与 rejection-cache key 包含 field_initializer 标量，checkpoint 恢复它，cache bit17 区分该许可。

## 换行、恢复和输出

initializer 先消费合法 call/member/operator/template 续接，再完成分号产生式。显式分号属于 field span；合法换行或 class closing brace 可插入分号。逗号不是成员分隔符；computed comma key 和 Sequence initializer 都需要括号。

缺失 initializer 保留零宽 Error child 与真实诊断位置，后续字段仍可解析。错误 tail 有界同步；暂未支持的方法、static block 保留恢复节点、包含 nested formals/template/regexp 的范围，以及后续字段/语句锚点。恢复的类和字段不能被 printer 当作有效类输出。

Printer 支持 pretty/compact，保留 raw 键、私有 spelling、computed/static/value、注释顺序和必要括号，为字段输出显式分号。完整 reachable payload、nullable、bits、Name/Reference、raw literal、children、comments 由语义往返验证；独立源位置/结构测试与完整原始参考另行验证。

## 固定参考边界

固定 Yuku commit `f215d1f25322751162ec46219dfde5c7314396c4` 的原始 Git blobs、snapshots 和 MIT 许可证保留在 [manifest](../third_party/yuku_class_fields/manifest.json)。两个完整 field-only 源（Script 的 await identifier 和 Module 的 allowed positions）要求本项接受并逐字段匹配原始 AST。

包含 method 或 export 的另外三个完整源保留给 P2-04.05 / P2-05.05，不能截取后声称整源通过。原始 class-field-yield snapshot 的 diagnostics 为空，Yuku 参考接受它；目标的 class strict IdentifierReference 规则要求拒绝裸 yield。这个原始接受差异需要在完整 method 依赖就绪后按规范登记，保留源和原期待，不能改写成 upstream rejection。

P2-04.05现已验收完整yield/bigint源并保留原期待：yield在36..41、82..87明确生成ExpectedExpression，原Identifier位置按明确规则投影为ErrorNode，并比较完整本地恢复树；bigint的两个历史注册全字节相同且完整AST/往返通过。包含export的完整源仍登记P2-05.05。真实命令与其他class差异见[P2-04.05](evidence/P2-04.05.md)。
