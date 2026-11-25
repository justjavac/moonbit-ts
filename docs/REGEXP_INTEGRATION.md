# RegExp literal 接入合同

状态：P2-06.07 DONE，基线1dd045a；独立validator及所有literal接入通过完整native验收。本文件冻结REGEXP_INTEGRATION_DRAFT中的实现选择；真实源码、828双模式/106902literal/19968变异、35C/12ABI、19200samples/16PID/778SHA及最终独立复核见[evidence](evidence/P2-06.07.md)。

## 输入、节点与诊断

Scanner继续负责literal delimiter、完整flags和源UTF8；仅对RegExpLiteral token执行完整validator。parser反向读取已通过词法检查的最多八个flags，得到pattern byte Span与mask；通过同一SourceText构造RegExpInput，不重新扫描body来提取parts，不建立pattern String/匹配IR。

Valid发布既有RegExpLiteral字段。Invalid发布同一raw pattern/mask/span并置RECOVERED，生成稳定parser诊断1072 InvalidRegExpPattern，参数为`Number(RegExpCode::id())`；原始UTF8原因保持1006 InvalidUtf8。节点结构仍可由Tree.validate核对，printer拒绝RECOVERED。后续suffix、statement与delimiter正常恢复，不把grammar错误转成InvalidAst。

diagnostics schema递增至27，既有IDs不改变。原因ID属于regexp公开类型拥有者；原生失败路径使用整数参数，消息在消费者请求时格式化。原因ID独立于enum内部discriminant，未来新增原因只能追加。

| ID | RegExpCode |
| --- | --- |
| 1 | InvalidUtf8 |
| 2 | UnexpectedCharacter |
| 3 | InvalidGroup |
| 4 | UnterminatedGroup |
| 5 | UnterminatedClass |
| 6 | UnterminatedEscape |
| 7 | InvalidEscape |
| 8 | InvalidReference |
| 9 | InvalidQuantifier |
| 10 | QuantifierOutOfOrder |
| 11 | NothingToRepeat |
| 12 | InvalidRange |
| 13 | WorkLimit |
| 14 | DepthLimit |
| 15 | CaptureLimit |
| 16 | InvalidName |
| 17 | UnboundName |
| 18 | DuplicateName |
| 19 | InvalidModifiers |
| 20 | InvalidProperty |
| 21 | InvalidUnicodeSet |
| 22 | InvalidClassString |
| 23 | InvalidStringNegation |

## 总预算与事务

source.length已由parse入口收费；当前steps还包括token、反向flag metadata、rescan、lookahead和推测工作。literal validator使用剩余`max_steps - steps`作为max_work与max_captures，用`max_depth - depth`作为max_depth，返回后先将实际成功work计入Context::charge。捕获注册本身收费，因此捕获表受总work约束，不消耗一个AST node per capture。

Limited通过私有ParseStop::RegExpLimit携带值类型RegExpDiagnostic。parse入口生成一次WorkBudgetExceeded(2002)，保存实际pattern byte span与原因13/14/15，然后发布owning空Program。承载实际原因的停止不会变为语法诊断或未校验literal，清理不再收费。AST逻辑深度与regexp group/class合计受限；native物理parser上限继续128。

同步checkpoint恢复scanner/collector/AST/诊断/共享scratch；steps和nonce单调，不回滚真实校验成本。regexp工作区在每次validate内部拥有，parser不缓存可变validator状态。资源停止的值诊断独立于已弃的诊断数组，必须在async-call/arrow/default-parameter、function/class/module各边界仍传播到入口。

## 验证与性能边界

固定原始Yuku全源与snapshot、独立literal/grammar组合、Legacy/u/v与flag subsets、非BMP前缀/spans、恢复、资源阈值、事务/raw变异、collector/old generation都需验证。独立构造pattern可以为空或含raw换行；literal必须符合额外词法规则，`//`是comment，不机械包装standalone所有正例。VM仅compile-only；已有规范/版本差异继续逐项分类。

原生验收保留before与当前实际C/EXE、明确相同语料/options和全部结果消费、release/print/batch口径。接入前parser只验证词法边界，所以包含regexp的before/after表示新增功能的成本；不能宣称它们功能等价或推导加速。全功能当前结果、layout/work/lifetime与测量期SHA须最终复核。P8继续CPU/allocator/稳定性能及Windows/Linux/macOS门禁；当前.07不提前宣称这些已通过。
