# P2-05.01 root source-goal 合同与实施入口

这是class综合验收期间准备的下一工作包设计；P2-04.05完整验收后才能认领，不代表模块语法已实现。

## 范围与可观察行为

内存parse继续显式接收Lang与Script/Module/CommonJs目标，不根据源码中的import/export偷偷切换目标。CLI的`.mjs/.mts`选择Module，`.cjs/.cts`选择CommonJs；普通`.js/.ts/.jsx/.tsx`沿用已有Module默认值，`--source-type`覆盖路径推断，`--lang`独立覆盖语言推断。大小写扩展名、Windows/Linux/macOS路径、未知扩展名显式lang和无参数错误需要实际CLI验证；这里不读取package.json/tsconfig、不实现文件resolver。

Module根为strict、支持顶层Await；Script根sloppy但directive可切strict，顶层return与new.target非法；CommonJs根提供return/new.target wrapper许可，顶层Await不进入模块语法。CommonJs目标是原生编译器的明确语法模式，完全不需要Node运行时、N-API或npm包装。Function/arrow/class field/method/static block恢复既有独立frame；static block即使处于CommonJs也不能直接return/await。

Lang与SourceType分开：JavaScript处理本包已实现语法，TS/JSX/TSX在P3完成前返回明确UnsupportedLanguage，但请求的goal与owning source/tree保持一致。任何syntax/budget/unsupported返回都保留source generation，不会在错误结果中丢失root目标。

## Program数据与边界

P2-05.01应将SourceType设为一个公共、无循环依赖的owner，并让parser/root facade重导出同一类型；不得维护两份相近enum。Program热记录第三槽目前保留为零，可存放scalar goal，继续保持HotNode16/Span8/IndexRange8/NodeData48及node IDs稳定；typed Program projection公开body与goal，Tree/ParseResult/CLI输出都检查同一目标。需要递增AST schema，更新builder/projection/validator、完整consumer、codegen和所有固定/生成adapter，并实际编译检查C布局，不能仅凭槽位草案宣称ABI保持。

从外部Tree创建ParseResult时明确检查root目标与source_type一致；不通过暗中复制整棵AST或改写输入来制造一致。成功与owning empty-tree路径都由正确goal创建Program。ESTree参考的CommonJs依旧投影为`sourceType: script`，同时单独检查内部root与ParseResult的真实CommonJs值；不能把参考格式当成产品goal类型。

本项只完成目标、Program合同与顶层context，static import/export节点由P2-05.02/.03新增。现有dynamic import/import.meta保留对应能力并按目标检查，扩展source/defer/assert proposals在P2-05.04另行锁定。作用域导出绑定冲突、module resolver、Program dependency graph仍分别属于P4/P7。

## 实施与验收

1. 在9630846之后已验收的P2-04.05提交上记录CLI/内存root基线，清楚区分已有正确行为与本项修复；不能把原来就通过的根上下文标为新增。
2. 追加Program scalar goal，统一公共类型owner；更新builder/validator、empty-tree路径、from-tree合同及facade/CLI文档，检查类型接口变动。
3. 用独立期望验证三goals×四Lang的root/body/spans、strict/directives/return/new.target/Await，组合ordinary/async/generator/arrow/class key/field/method/static、NoIn与resource profiles。错误组合精确code/span/params，后续语句anchors、optional tables、预算/事务/old-owner验证不可缺失。
4. 更新固定AST/独立模型adapter与全字段consumer，回归class、function、statement、expression的完整源；所有成功case完成pretty/compact semantic round trips与fixed points。保留sourceType参考投影差异。
5. 执行完整native debug/release、生成C/ABI、成功goal语料的time/memory与冻结期输入复验；只有真实证据与机器审核通过才标DONE并进入static imports。Windows以外验收与P8 profiler继续保持实际未完成状态。
