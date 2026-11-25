# RegExp v 集合与字符串

状态：P2-06.05 DONE，基线510bbc7。814项debug/release、24条native链、15,639项独立模型/VM与1,371个精确spans通过。31个完整C定义确认Frame24B/Character12B及计时/释放边界；两次完整48,000样本/160组统计、24 PID和1009当前SHA独立复核通过。完整validator/parser继续.06/.07。

## Grammar与模式

规范为已固定ECMA-262 2025完整22.2.1、22.2.1.8和表71。v使用nested classes、union、intersection和subtraction；u/Legacy继续各自ordinary class规则。所有输入仍为原始SourceText的UTF-8 byte span，v字符值按code points处理。

ClassUnion允许ClassSetCharacter、ClassSetRange、NestedClass、character-class/property escapes与q disjunction相邻。ClassIntersection/Subtraction的两侧只能是ClassSetOperand，不能直接混入range或union；要组合时显式嵌套，例如`[[a-z]&&[b-d]]`。同一层不能混合`&&`与`--`。`&&`后有明确lookahead约束，原始`&`不得紧接；`[a&&&]`非法，`[a&&\&]`合法。

ClassSetCharacter禁止原始`( ) [ ] { } / - \ |`，方括号由nested class grammar处理。19个保留double punctuators来自完整规范，包括`&& !! ## $$ %% ** ++ ,, .. :: ;; << == >> ?? @@ ^^ `` ~~`；`&&`只有在完整intersection位置才是operator。单字符和转义遵循各自grammar；最前面的`^`是negation，故`[^^]`与`[a^^]`有不同接受结果。

## 字符串与MayContainStrings

q disjunction读取空或非空ClassString alternatives。每个alternative只能由ClassSetCharacter组成，禁止property/class escapes、嵌套q或原始set syntax characters。仅保存长度0、1、至少2的标量事实，不保存每个字符串内容或展开字符集合。

| 语法事实 | MayContainStrings |
| --- | --- |
| 单code-point字符、range、普通character-class/property escape | false |
| q中的空或多code-pointalternative | true |
| q中全部alternatives恰好一个code point | false |
| 表71任一字符串属性 | true |
| Union | OR |
| Intersection | AND |
| Subtraction | 保留左侧 |

Unicode surrogate escapes沿用现有完整CharacterEscape语义：固定高/低surrogate组合可表示一个code point，brace高surrogate与下一独立escape仍是两个字符。字符串属性正p在v合法；负P strings非法，u拒绝这些lone string-property names。负class的最终MayContainStrings必须false，因此`[^\q{ab}&&a]`可以接受，`[^\q{ab}--a]`拒绝；不能通过外层intersection取消一个本身非法的inner negative class。

## 资源与原生表示

显式Array[ClassFrame]驱动非递归loop，group/class共享depth budget，读取、比较、frame动作及失败lookahead都收费。ClassFrame只有六个32位字段，Character记录value/is_set/may_strings。源码不为每个字符创建regexp AST、String或matching set。

原C中被忽略的Array::pop[ClassFrame]返回Some会分配；源码已改为读取当前frame后truncate有效长度，实际当前C确认该pop路径消失。frame仅含scalars，没有source/heap引用，所以保留backing slots不保留失效引用。构造/观察/释放、24 PID内存协议与测量期SHA已验收；轮次变慢和旧EXE被build替换的事实完整保留，不宣称零分配或稳定速度倍数。

InvalidUnicodeSet用于v class/operator/reserved syntax错误，InvalidClassString用于q grammar错误，InvalidStringNegation用于完整负class包含string的early error；原InvalidEscape/InvalidProperty/InvalidRange/source encoding/resource诊断保持各自责任。源码坐标与旧generation仍由Validation持有。

[当前证据](evidence/P2-06.05.md)记录全部成功与失败；完整validator/parser接入继续.06/.07。
