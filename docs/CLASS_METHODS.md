# Class methods、constructors 与 accessors

本文是已验收 P2-04.03 的源码合同，范围为纯 MoonBit native 的 JavaScript class 成员解析、紧凑 AST、打印、恢复与预算；651双模式tests、90完整C定义、6000raw samples/六PID/350测量期指纹和最终机器审核通过，详见 [进度](../PROGRESS.md) 和 [证据](evidence/P2-04.03.md)。

## 成员与名称

支持普通、async、generator、async generator methods，getter/setter、public/private/computed keys、static methods 与 base/derived constructors。方法 key 接受 IdentifierName、PrivateIdentifier、String/Numeric/BigInt literals 和 computed AssignmentExpression；计算键中的未分组逗号不作为合法键。

`static()`、`async()`、`get()`、`set()` 是普通方法名。修饰词必须没有 Unicode escape；async 与其 key/star 之间不能有 LineTerminator。static/get/set 可跨行，async 跨行时作为 ASI 字段结束。`g\u0065t\nm(){}` 保留转义字段及下一行方法；`g\u0065t m(){}` 产生字段结束诊断。转义的普通方法名继续合法。

非 static、非 computed、public 的 canonical constructor 名称形成 Constructor，包括字符串键和 Unicode escape 等价名称。static constructor 与 computed constructor 是普通 Method。Constructor 不能为 async/generator/getter/setter，同一个 ClassBody 不能有两个实例 constructor。Private #constructor 与非 computed 的 static public prototype 成员禁止；字段名称规则沿用 [CLASS_FIELDS](CLASS_FIELDS.md)。

Getter 要求零参数，setter 要求一个非 rest 参数；setter 可用 default/destructuring。所有 class 方法的参数须唯一，且遵守 strict binding、rest/default、实际 use-strict 与非简单参数的既有规则。普通 public 方法重名合法。Private 重名/配对与 static blocks 现按 [P2-04.04合同](CLASS_STATIC.md) 校验，跨作用域绑定与 private 引用解析归 P4。

## 上下文

Key 在 caller 的 Await/Yield/new.target/super/parameter/field-arguments frame 中解析；class strictness 已激活。方法 formals/body 使用独立函数 frame：strict、new.target 与 super property 为 true，Await/Yield 由该方法的 async/generator 前缀决定，body 允许 return，loops/switches/labels 不继承 caller。

仅 derived Constructor 开放 super call；base constructor、其他方法和 static constructor 拒绝 super()。箭头继承 lexical new.target/super permissions，普通嵌套函数重建自己的权限并清除 super。Field initializer 内创建的 class 方法允许自己的 arguments；嵌套 class 的 computed key 仍受外层 field arguments 规则约束。

Ordinary cover 转为 arrow parameters 后，补查 class heritage 和 MethodDefinition/PropertyDefinition 的 computed keys，跳过它们自己的 function/body/initializer 边界。成功、诊断与 work stop 恢复 caller frame、depth 和临时列表；完整 rollback 由组合 checkpoint 负责，work 与 nonce 不回退。

Script/CommonJs 的普通方法可将 await 用作局部 binding/reference，Module 的 reserved-await 限制继续生效。顶层 computed new.target 在 CommonJs wrapper goal 中合法，在 Script/Module 中需要外层函数许可。TypeScript mode 的完整 grammar 仍由 P3 接入。

## 紧凑 AST

Schema v15 追加 MethodDefinition71，原 1～70 IDs 保持不变。MethodDefinition 的三个 hot word 为 key ID、anonymous FunctionExpression ID、member bits；方法本身不新增 extras record。

| 位 / 字段 | 表示 |
| --- | --- |
| p0 | required key NodeId |
| p1 | required anonymous FunctionExpression NodeId |
| p2 bits 0～1 | Method0 / Get1 / Set2 / Constructor3 |
| p2 bit 2 / 3 | computed / static |
| function flags | ASYNC / GENERATOR |
| function extras | 既有八-word name/parameters/body/type slots |

Children 为 key、function；function children 为其参数/type/body 的既有 source order。Method span 从前缀开始到 body 结束，function span 从 formals 的开括号到 body 结束。Nullable class/field slots 仍用 NULL_NODE，与合法 NodeId0 不同。

Builder/Tree 校验 ID、reserved bits、flags、postorder、key kind、anonymous function shape、Block body 和 constructor form。名称、参数 arity 与语法许可由 parser 校验；printer 另拒绝不一致的 accessor 参数及任何 recovered 成员。ClassBody 的 list 接受 fields、methods 与带 RECOVERED 的 ErrorNode。

## 打印与恢复

Pretty/compact printer 输出 static/async/star/get/set、raw/private/computed keys 和既有 formals/body，保留必要分组、注释和函数 directive 语义。字段输出显式 semicolon，方法通过 body brace 分隔。Round-trip comparator 和 benchmark consumer 都消费 kind/computed/static、function flags、nullable/type/parameter slots、source roles、raw text 与 child edges。

Malformed method head/body、重复 constructor、invalid accessor/super/strict 规则产生结构化诊断。缺失 body 保留零宽 recovered Block；错误前缀使用有界恢复，识别 nested formals、templates 和 regexp，保留后续字段、方法及外层 statement anchors。Nesting/node/work/output 预算停止均返回 owning 结果或 checked error。

## 原生验收

完整验收包括同输入 before/after、native debug/release、key/grammar/context/AST/span/semantic round trips、恢复/预算/checkpoint 变异、旧 fixed/generated oracle、实际 C ABI 与完整函数定义，以及成功 method corpus 的时间/内存和测量指纹。

固定参考来自 Yuku `f215d1f25322751162ec46219dfde5c7314396c4` 的两个完整源：class-async-line-terminator、bigint-class-property-key；源码、snapshots、MIT 与 SHA256 保存在 [manifest](../third_party/yuku_class_methods/manifest.json)。逐字段核对 AST 和注释，不切片；BigInt reference 的 decimal/string marker 约定显式验证，其他 radix/separator 的 native raw/lexical 覆盖继续保留。

时间区分 parse-core、完整消费/释放、parse-print-core、完整打印消费/释放与 batch10，token off/on 分开，保留所有 raw samples。内存按六个新进程 baseline→retained→released 观察；C 静态无 direct malloc 不替代完整调用链的 allocation/RC/CPU profiling。P8 性能收敛与 Linux/macOS 验收仍属于完整 goal。

示例：[class-methods.js](../examples/class-methods.js)。
