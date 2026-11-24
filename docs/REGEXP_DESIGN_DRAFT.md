# P2-06.01 regexp validator 设计输入

状态：本设计输入已由正式REGEXP.md承接；P2-06.01规范/来源/native输入合同已验收，完整regexp grammar继续.02～.07。P2-05.05完整native验收已通过并提交1c87ec4；本草案自身不增加DONE计数。

拟定表示与预算决策见[ADR-0008](adr/0008-native-regexp-validation.md)，状态Proposed。

正式实施合同见[REGEXP.md](REGEXP.md)；已经存在的RegExpInput/RegExpMode与后续validator入口分别标注。规范全文确认2025 modifier groups及MightBothParticipate、精确属性表/MayContainStrings等规则；完整grammar仍待.02～.07。

## 已核对输入

基线为ECMA-262 2025，项目Unicode已固定17.0.0（third_party/unicode/unicode.lock.json）。现有UCD仅有UnicodeData/DerivedCoreProperties等lexer事实；进入本项还须按regexp所需属性/别名/字符串属性补齐完整来源、许可和SHA256，不能把ID_Start/ID_Continue表当作完整regexp属性集合。

现有lexer/regexp.mbt保存原始pattern边界并校验consumed UTF-8、literal终止和完整flag run。d/g/i/m/s/u/v/y使用稳定bit0～7，u/v互斥；AST RegExpLiteral仍为pattern Span与flags UInt32，无新增类型需求。parser/literals.mbt已经在primary位置选择regexp goal；pattern grammar还未验证。

本地Yuku完整输入regex-after-arrow-function.js和regexp-literal-flag-errors.js及原始snapshot可供固定参考。实施时锁定原始commit/blob与全部bytes，不截取失败位置，不从native接受结果创建期望。更多regexp规范正负例、UnicodeSets和named-group范围须在.01合同中明确登记，后续.06逐项执行。

## 责任与表示

validator使用纯MoonBit native，读取同一个owning SourceText中的pattern范围。外部位置为UTF-8 byte offsets；grammar的character value语义区分legacy UTF-16 code units与u/v code points，保留raw与Unicode escape拼写。Source UTF-8校验与pattern escape/值验证分别记录，不能把cooked surrogate当作坏源UTF-8。

不用matching engine替代grammar验证，不执行pattern、不加载模块。先明确legacy/u/v、Annex B、quantifier/assertion、captures/forward references/named groups/disjoint alternatives、property别名精确匹配与v string/set规则。新错误代码及参数在diagnostics登记；budget停止和无效pattern是不同结果，所有span必须回指有效源范围。

建议内部使用带byte frontier的标量reader、显式有限深度栈和共享capture/name/reference表，公共结果只暴露验证状态、诊断与消耗的预算。是否保存regexp IR留给需要该IR的后续产品责任；parser当前只需要完整验证，不为每个字符创建通用AST节点。布局与容量先用真实native/C及语料证明，避免仅凭类型设计声明速度或零分配。

## 本轮补充的实施边界

以下是P2-06.01待落地的合同要求，尚未创建validator公共API或宣称语法通过。模块.05测量期的全部生产源与工具保持冻结；本草案不在其测量输入清单内。

1. 公共具体类型由非internal的regexp包持有；facade只作公开转出。输入采用SourceText、pattern Span和已知UInt32 flag mask，不先把整个pattern复制成MoonBit String。越界span/未知bit/u-v冲突属于调用输入错误；合法输入里的语法错误、源UTF-8错误与预算停止分别有结构化结果。结果保留源与诊断的owning身份，复用下一次validator工作区不能改变旧结果。
2. 扫描器读取原始UTF-8字节，同时维护legacy UTF-16 code-unit或u/v code-point语义。raw非BMP字符和Unicode escape使用一致的值语义；legacy reader若暂存low surrogate，必须以明确的pending状态和已收费步骤保证推进。name按decoded scalar比较，不做NFC/NFKC归一化；当前lexer已公开identifier_start/identifier_continue，可直接复用固定Unicode17的事实。
3. 准备一个明确收费的capture/name预扫描，再校验完整grammar，避免前向数字backreference、legacy octal和是否存在named capture的判断依赖不完整前缀。预扫描必须正确区分escape、普通character class和v嵌套class，不能以简单括号计数代替语法。每个pass的原始字节、栈动作、名称比较及reference解析都计入work；操作前用remaining-work减法检查，避免溢出，失败时不回滚已消耗work。
4. Capturing group编号、名字原始span、canonical hash及disjunction/alternative位置保存为紧凑记录或索引表。转义名字hash碰撞还要做完整scalar比较。duplicate names的互斥alternative规则由固定ECMA文本和独立正负例定义；不能只用全局Set拒绝所有同名group，也不能用哈希相等代替名称相等。大重复名/深层分支必须有工作上界和真实复杂度测试。
5. Quantifier上下界可能远超Int32/UInt64；先按decimal raw span去掉前导零，再比较长度/字节序，不把溢出视为合法无限大。legacy malformed braces/identity escape/quantified lookahead与u/v的拒绝政策分开；字符类range端点必须区分单字符值、character-class escape和v set/string operand。
6. Unicode属性校验需要UCD PropertyAliases、PropertyValueAliases、Scripts及相关emoji/字符串属性完整原件与许可。ECMA允许的binary names、GC、Script/Script_Extensions及v字符串属性分别登记；属性/别名区分大小写且不采用Unicode loose matching。validator验证语法和字符串属性元数据，不实现正则匹配。v class的MayContainStrings还须覆盖空字符串及多code-point字符串，参与否定、range、intersection/subtraction规则。
7. parser接入时将validator实际work计入Context::charge所维护的总预算，保持完整token/pattern span和后续恢复anchor。pattern错误不能转成InvalidAst；工作停止仍返回合法owning Program。standalone validator与完整literal parser分别有native基准，grammar配置、输入大小、token开关、消费者/释放口径及C/源码/可执行hash一致后才能作性能结论。

正式进入.01后先锁原始来源与API合同测试，再逐项完成.02～.07；这里的选择仍需要固定规范、当前Moon工具链和实际行为验证。模块.05的C/固定源结果不会被转记为regexp grammar或性能证据。

## 子项结束条件

| ID | 必需内容 |
| --- | --- |
| P2-06.01 | 固定完整grammar/Unicode事实与原件；公共/内部API、坐标、flag、budget、诊断及oracle合同；这里只是输入草案 |
| P2-06.02 | alternatives/atoms/assertions/classes/quantifiers、legacy/u escapes与Annex B矩阵 |
| P2-06.03 | captures/lookaround/names/数字与命名backrefs、前向引用及disjoint-alternative duplicate names |
| P2-06.04 | 完整允许的GC/script/binary aliases，精确匹配和Unicode来源生成校验 |
| P2-06.05 | v nested sets、intersection/subtraction、strings/\q/字符串属性、范围与否定约束 |
| P2-06.06 | 完整固定/独立生成/变异oracle，legacy/u/v接受、byte spans、budget与失败原件 |
| P2-06.07 | 每个literal接入完整validator、parser恢复/生命周期、实际C与native时间/独立内存证据 |

旧lexer flags/boundary测试不算pattern grammar完成。G2、P3～P8和跨系统验收继续按完整目标实施；新的validator公共接口须在本项正式实施时由当前Moon工具链检查，不能把这里的表示建议视为已存在API。
