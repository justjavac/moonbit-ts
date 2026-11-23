# P2-05.01 root source-goal 合同与实施入口

P2-05.01在0a41d1a基线上已验收DONE；实现采用[ADR-0005](adr/0005-program-source-goals.md)，实际记录见[evidence/P2-05.01.md](evidence/P2-05.01.md)。684native debug/release、16命令、三个C单元/107完整定义、6000时间samples/六内存PID与509测量期指纹全部通过最终机器审核。下一项static import/attributes见[IMPORTS](IMPORTS.md)，static export按.03实现。

## 范围与可观察行为

内存parse继续显式接收Lang与Script/Module/CommonJs目标，不根据源码中的import/export偷偷切换目标。CLI的`.mjs/.mts`选择Module，`.cjs/.cts`选择CommonJs；普通`.js/.ts/.jsx/.tsx`沿用已有Module默认值，`--source-type`覆盖路径推断，`--lang`独立覆盖语言推断。大小写扩展名、Windows/Linux/macOS路径、未知扩展名显式lang和无参数错误需要实际CLI验证；这里不读取package.json/tsconfig、不实现文件resolver。

Module根为strict、支持顶层Await；Script根sloppy但directive可切strict，顶层return与new.target非法；CommonJs根提供return/new.target wrapper许可，顶层Await不进入模块语法。CommonJs目标是原生编译器的明确语法模式，完全不需要Node运行时、N-API或npm包装。Function/arrow/class field/method/static block恢复既有独立frame；static block即使处于CommonJs也不能直接return/await。

Lang与SourceType分开：JavaScript处理本包已实现语法，TS/JSX/TSX在P3完成前返回明确UnsupportedLanguage，但请求的goal与owning source/tree保持一致。任何syntax/budget/unsupported返回都保留source generation，不会在错误结果中丢失root目标。

## Program数据与边界

P2-05.01将Lang/SourceType设为公共ast包拥有的同一类型，并让parser/root facade重导出；不维护相近enum副本。Schema17的Program热记录第三槽用低2bits存goal、接着2bits存Lang；默认JS/Module仍为zero，node IDs稳定。Typed Program projection公开body/语言/goal，Tree/ParseResult/CLI输出都检查一致性。当前三个真实C单元确认HotNode16/Span8/IndexRange8/NodeData48、Parsed16、Context232、GrammarFrame48/ParserState120/Checkpoint288；encoder/scalar decoder/checked Tree getters直接定义无malloc，完整调用链动态分配/RC仍待P8。已更新builder/projection/validator、完整consumer、codegen与固定/独立生成adapter。

从外部Tree创建ParseResult时以root语言/goal为默认，显式覆盖不一致返回结构AstError，不通过复制整棵AST或改写输入制造一致。成功与owning empty-tree路径都由请求的语言/goal创建Program；parse仍以diagnostics表达语法/预算/unsupported结果。ESTree参考的CommonJs依旧投影为`sourceType: script`，同时单独检查内部root与ParseResult的真实CommonJs值；不能把参考格式当成产品goal类型。

本项只完成目标、Program合同与顶层context，static import/export节点由P2-05.02/.03新增。现有dynamic import/import.meta保留对应能力并按目标检查，扩展source/defer/assert proposals在P2-05.04另行锁定。作用域导出绑定冲突、module resolver、Program dependency graph仍分别属于P4/P7。

## 实施与验收

1. 在已验收的P2-04.05提交0a41d1a上记录CLI/内存root基线，清楚区分已有正确行为与本项修复；48/48原有grammar行为保持，不计作新增语法。
2. 追加Program scalar goal，统一公共类型owner；更新builder/validator、empty-tree路径、from-tree合同及facade/CLI文档，检查类型接口变动。
3. 用独立期望验证三goals×四Lang的root/body/spans、strict/directives/return/new.target/Await，组合ordinary/async/generator/arrow/class key/field/method/static、NoIn与resource profiles。错误组合精确code/span/params，后续语句anchors、optional tables、预算/事务/old-owner验证不可缺失。
4. 更新固定AST/独立模型adapter与全字段consumer，回归class、function、statement、expression的完整源；所有成功case完成pretty/compact semantic round trips与fixed points。保留sourceType参考投影差异。
5. 完整native debug/release、生成C/ABI、成功goal语料time/memory与冻结期复验均已实际通过，最终机器审核退出0。隔离工具链与--jobs 1构建限制、真实失败、原始metadata更正和轮次漂移见证据；Windows以外验收与P8 profiler继续保持实际未完成状态。
