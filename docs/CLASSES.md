# Class grammar 与原生存储合同

P2-04.01 DONE，基线 `6a5fcae`。Class declaration/expression、nullable name/heritage、空body/semicolon、LeftHandSideExpression heritage和strict边界已验收，见 [真实证据](evidence/P2-04.01.md)。608双模式tests、6000raw samples/六PID/双C ABI/257指纹复验通过。Fields/private keys/initializers、methods/constructors/super call、static blocks分别归P2-04.02～.04，完整固定/生成oracle与三个完整deferred源归P2-04.05。不能用空类验收代替完整class门禁。

上述成员与综合阶段现已全部验收，P2-04五个子项与父项DONE；完整当前class源、原functions三个deferred源、独立模型、恢复/事务/native与真实差异见[CLASS_TESTING](CLASS_TESTING.md)及[P2-04.05证据](evidence/P2-04.05.md)。Module/regexp/full JS、TS、P4引用和跨系统继续后续工作包。

ClassDeclaration67、ClassExpression68使用HotNode的三个直接ID槽：nullable name、nullable super_class、required ClassBody69。NULL_NODE与合法NodeId0保持不同，类本身不分配extras record；ClassBody使用共享extras的ordered member range，空列表零words。Schema追加到v13、69kinds，原1～66IDs/flags和HotNode16/Span8保持不变。Builder预检name为Identifier或ErrorNode、body为ClassBody、引用/flags/span/capacity；Tree逐字段projection、子节点按name/heritage/body顺序、检查member range和postorder。TS字段在其阶段按真实使用扩展，当前不伪装为已支持。

普通declaration必须有名字；expression可匿名，`extends`为未转义keyword时不被当成名字。类名、heritage及body均为strict code，class binding不能使用eval/arguments/strict reserved names或canonical escaped equivalents。Await/Yield、新目标和外层HomeObject只按各自grammar参数继承；heritage保留caller Await/Yield/new.target/super及parameter义务，不能因为进入class而开放外层禁止的许可。完成/诊断返回后恢复caller strict/loop/label/function/parameter/super frames，预算停止也恢复当前class所改状态。

Heritage只读LeftHandSideExpression，不读取ungrouped unary/update/assignment/conditional/arrow/infix。括号内恢复完整Expression/+In；calls/new/member/tag/template/optional-chain使用既有grammar，嵌套class同样有depth/work/node预算。Printer在省略parens时恢复heritage必要分组，statement起始class expression及postfix链恢复分组；nullable name/heritage、raw spelling和comments保持，unsupported/recovery树显式拒绝输出。

P2-04.01验收范围的ClassBody为空内容和可忽略semicolon；后续接入的fields与initializer合同见 [CLASS_FIELDS](CLASS_FIELDS.md)。尚未接入的完整members保留diagnostic和有界source-backed ErrorNode，不能静默变成成功空body；嵌套花括号不吞掉外层class closing brace，后续statement锚点保留。恢复、class strict/name、UTF8/UTF16、three goals/two parens/table policies、NoIn/+In与外层许可、同步事务/预算/旧owning snapshots均有独立期望测试；AST corruption验证storage边界。

本项需真实native before/after、parser/AST/printer窄回归、全量debug/release、info/fmt、旧oracle回归、成功class语料及C ABI、6,000raw samples/六memory PID/测量指纹。性能收敛、class完整交叉和跨系统继续其必需工作，不从不同语料的历史基线推导速度优势。
