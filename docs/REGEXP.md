# RegExp native 输入、完整语法与验收合同

状态：P2-06.01～.07 DONE。完整standalone Legacy/u/v validator与所有parser literal已验收；828双模式/106902完整literal/39302精确诊断、19968变异、35C/12ABI、19200samples/16PID/778SHA最终独立复核见[当前证据](evidence/P2-06.07.md)及[接入合同](REGEXP_INTEGRATION.md)。standalone的100196项原始规范语料与测量期继续保留在[.06证据](evidence/P2-06.06.md)；输入对象构造成功只表示输入合同成立。

## 来源与语言边界

规范为ECMA-262第16版（June 2025）。`third_party/regexp/spec/ecma262-2025.html`保存全文，包括22.2.1、22.2.1.1、Unicode属性表69～71与Annex B.1.2及法律告示。Unicode数据固定17.0.0，包含PropertyAliases/PropertyValueAliases、Scripts/ScriptExtensions、emoji-data/sequences/zwj-sequences，以及既有ID_Start/ID_Continue/UnicodeData/ReadMe/许可原件。Yuku固定f215d1f25322751162ec46219dfde5c7314396c4，保存完整lexer/literals、两个完整JS输入及完整snapshot/MIT许可。

所有来源、URL、版本marker、bytes、SHA256和Git blob见`third_party/regexp/manifest.json`；每次实际复验写新证据，不覆盖旧失败。产品由MoonBit执行语法验证，AST/source在同一native进程中使用。模式执行与正则匹配不属于编译器的验证入口。

| 配置 | 值语义 | 语法参数 |
| --- | --- | --- |
| 无u/v | UTF-16 code units | Legacy，应用B.1.2规定的兼容grammar/early errors |
| u | code points | UnicodeMode=true、UnicodeSetsMode=false |
| v | code points | UnicodeMode=true、UnicodeSetsMode=true |

NamedCaptureGroups参数与前向reference/legacy identity规则依据完整Pattern及Annex B确定。捕获预扫描正确处理escape与不同class模式，所得事实随后仍接受完整grammar核对。捕获计数达到2^32-1即为规范错误；产品还受32位源范围及明确资源限额约束。

## 已实现的公开输入API

类型拥有者为`justjavac/ts/regexp`，facade公开转出`RegExpInput`、`RegExpMode`、`RegExpInputError`。公共具体类型不放到internal包。

```mbt nocheck
RegExpMode::from_flags(UInt32) -> RegExpMode raise RegExpInputError
RegExpInput(SourceText, Span, flags~ : UInt32 = 0U)
  -> RegExpInput raise RegExpInputError
RegExpInput::source(Self) -> SourceText
RegExpInput::span(Self) -> Span
RegExpInput::raw(Self) -> BytesView
RegExpInput::flags(Self) -> UInt32
RegExpInput::mode(Self) -> RegExpMode
```

mask沿用lexer稳定值：d=1、g=2、i=4、m=8、s=16、u=32、v=64、y=128。未知bit与u/v同时存在是InvalidFlags，192合法mask和64种u/v冲突分别测试。mask不能表示重复的raw flag letter，重复/未知/转义flag spelling继续由literal scanner检查。

Span为SourceText自身视图中的半开UTF-8 byte范围，排除literal delimiter和flags；空范围可用于constructor-style空pattern。输入先检查范围，再检查flags，错误保留原始span或mask。文件ID、generation及原始BytesView持续由输入拥有，源revise及另一工作区复用不能改变旧输入。构造不解码完整String，也不做NFC/NFKC名字归一化。

构造时允许范围内包含坏源UTF-8，或者`[(`这样的非法grammar；它只建立输入契约。后续validator把坏源编码报告为源错误，把合法编码里的无效pattern报告为pattern错误。

## 预算基础与后续入口

内部共享支持包`internal/regexpbudget`定义不可变值Budget：max_work/used、max_depth/depth、max_captures/captures。new拒绝负limit，零limit有效。charge先比较`amount > max_work - used`，负charge是内部契约失败；已成功的charges在后续停止后仍保留。enter/正常leave/capture各收费一次，并在操作前检查深度/计数容量。失败清理只释放工作区，不因总预算耗尽再阻止资源处置。

WorkLimit、DepthLimit、CaptureLimit表示资源停止，InvalidCharge/InvalidLeave表示内部契约失败。配置错误在公开入口映射到RegExpInputError::InvalidLimits；语言错误由诊断结果表示。共享预算类型不由facade转出。

以下入口及完整grammar已在.02～.07通过native验收；命名规则见[REGEXP_CAPTURES.md](REGEXP_CAPTURES.md)，属性、v sets及literal接入见对应正式合同：

```mbt nocheck
validate(
  input : RegExpInput,
  max_work~ : Int32,
  max_depth~ : Int32,
  max_captures~ : Int32,
) -> RegExpValidation raise RegExpInputError
```

三个资源限额由调用者明确提供。公开结果持有input、Valid/Invalid/Limited状态、诊断、实际work、capture count与peak depth；`RegExpValidation::input/status/diagnostics/work/captures/peak_depth`由regexp包拥有，facade转出并提供`validate_regexp`。.06源码已移除临时Unsupported及四个占位诊断，全部Legacy/u/v规则使用这三种结果。.03/.04命名与精确属性、.05 v strings/classes的验收见各自合同；.06完整100196项独立registry见[evidence](evidence/P2-06.06.md)。parser已提供当前剩余预算、把实际work计入Context::charge，并保留RECOVERED及结构化资源原因/span，见[.07合同](REGEXP_INTEGRATION.md)。

每个读取pass、UTF-16 pending unit、栈动作、reference处理、名字与属性比较都收费。一次charge可以为多个动作原子收费；所需amount超过余量时保留先前成功work，因此Limited的work可能小于max_work。前向capture预扫描和完整grammar校验分别计算成本；验证不会展开巨大quantifier、执行pattern或为每个字符分配通用AST节点。输入/栈/记录的实际C表示、容量与动态分配需由原件测量证明。

## 完整grammar责任

| 子项 | 必须实现的规则 |
| --- | --- |
| .02 | Disjunction/Alternative/Term、原始atoms、`.`、anchors/word boundary、普通classes、CharacterEscape/IdentityEscape、greedy/lazy Quantifier，Legacy/u/v与Annex B兼容政策 |
| .03 | 捕获/非捕获、正负lookahead/lookbehind、GroupName/RegExpIdentifierName、数字与命名前向backreferences、MightBothParticipate同名规则、2025 i/m/s modifier groups及上下文恢复 |
| .04 | 表69 GC/Script/Script_Extensions与精确别名、表70允许binary property及别名、lone GC/binary规则、正负property escape与完整来源生成/复验 |
| .05 | v嵌套class、union/intersection/subtraction、ClassSetCharacter/双标点/保留punctuator、range、ClassStringDisjunction/空及多code-point字符串、表71字符串属性与MayContainStrings约束 |
| .06 | 完整固定输入、独立grammar生成期望、正负/前向/别名/UTF-8/预算/变异oracle、诊断byte spans、VM reference版本/支持探测及失败原件 |
| .07 | 所有literal validator接入、恢复/事务/collector/owning不变量、当前native/C/真实语料时间与不同PID内存/测量期SHA，关闭P2-06父项 |

### Quantifier与escape

上下界先去掉前导零，再以decimal长度和字节序比较，覆盖远超Int32/UInt64的MV，不用整数溢出改变合法性。n>m拒绝；量词放置、相邻量词、lazy后缀、assertion量词的Legacy兼容规则均按规范处理。u/v要求完整合法Unicode escape并拒绝普通identity escape；legacy malformed braces/escape与octal/decimal政策独立检查。

raw非BMP字符、显式surrogate escape与成对escape区分UTF-16单位/code point语义。reader对legacy pending low surrogate有明确状态、步骤收费和推进证明。scalar字符名称复用Unicode17 lexer公开identifier_start/identifier_continue事实；source坏UTF-8与cooked surrogate是不同问题。

### Captures、名字与modifiers

捕获编号按规范source顺序，数字reference根据完整capture总数判断，legacy超范围decimal/octals采用Annex B。命名reference根据完整Pattern解析，不用当前已看到的前缀替代最终NamedCaptureGroups事实。名字按解码值比较且不归一化；hash相同须完整比较scalar值。

同名group根据22.2.1.1和MightBothParticipate判断，保留disjunction/alternative的整数身份与祖先关系。不同alternative的允许重复和能同时参与的拒绝分别有独立正负期望，处理成本有work上界。

2025 modifier grammar只接受i/m/s，可分别enable/disable。单侧无`-`的空modifier对应普通`(?:...)`；有`-`时两侧不可同时为空。各侧不得重复，同一字母不可同时出现在两侧。`(?i-:...)`和`(?-i:...)`按该固定grammar允许，未知字母、双侧重复和`(?-:...)`拒绝。当前入口只验证grammar，i/m/s不改变这里的语法参数；enable/disable位在group头验证，group栈恢复结构上下文，u/v字符模式保持输入值。匹配时的flag环境不由此入口构造。

### Unicode与v sets

表69只允许General_Category/gc、Script/sc、Script_Extensions/scx等规范列出的名字；values按PropertyValueAliases的精确拼写匹配。lone形式允许GC value或表70 binary name/alias，不把lone script值当作Script=...。不应用UAX44 loose matching，不忽略大小写/空格/连字符/下划线，也不接受Is前缀。

表71七个字符串属性为Basic_Emoji、Emoji_Keycap_Sequence、RGI_Emoji_Modifier_Sequence、RGI_Emoji_Flag_Sequence、RGI_Emoji_Tag_Sequence、RGI_Emoji_ZWJ_Sequence和RGI_Emoji。它们只在v允许，负property escape以及包含字符串的negated classes遵循规范early errors。每项的元数据和完整emoji来源一起复验。

MayContainStrings包括空字符串及多code-point字符串，按union/intersection/subtraction的规范组合规则传播。单字符value、character-class escape、range、set operand和string operand保留可区分的内部标量事实。v的嵌套、混合运算限制和双标点必须由完整grammar判定，不沿用普通class的单个in_class布尔状态。

## 诊断与正确性证明

诊断区分unexpected/delimiter、escape、quantifier、range、group/name/reference、property、v set、modifier和源UTF-8类别；每个已实现类别在diagnostics schema登记稳定身份、原始byte span和参数。parser集成时保留源错误/语言错误/资源停止边界，不把无效pattern转换为InvalidAst。负例检查原生类别、spans和恢复，不要求独立引擎的文字或恢复树完全相同。

所有正例whole source核对AST原始pattern/flags/ordered edges和owning元数据；独立生成器生成expected acceptance/value事实，不以validator输出创建期望。完整VM构造/compile-only只证明解析，不执行任何pattern或输入。参考记录engine/Unicode版本，unsupported modifier/Unicode17/同名group等情况独立列为支持探针，不覆盖规范期望。

预算与raw byte变异验证有限推进、合法range、真实已耗work、no rollback、正确停止状态与旧owning结果。错误期望中的mode/name/reference/顺序/span/属性等变异必须被比较器拒绝，正确原件仍可复验。

## Native验收

.01核对完整原件、严格check、输入/模式/预算/doc/facade测试、实际接口与合同探针C/容量/成本证据；它完成的是规范/输入合同。后续每项按真实覆盖增加grammar验收，.07使用全部成功语料测完整validator与literal parser。

时间分为standalone validation、parser core、完整消费/释放、print与batch，语料生成和源载入在计时外。Legacy/u/v与collector配置分别统计，保留原始samples、逐轮median/p95/p99、不同PID的retained/released计数。测量前冻结源、规范/生成表、tools、实际exe/C与toolchain，结束逐项SHA复验后更新进度。P8继续动态CPU/RC/allocator、真实对象存活、性能回归及Windows/Linux/macOS验收。
