# 静态 import 与标准 attributes

已实现JavaScript Module的静态import与标准`with`attributes。根目标依赖P2-05.01，实际功能、C/ABI和原生性能验收见[evidence/P2-05.02.md](evidence/P2-05.02.md)；完整项目状态见[PROGRESS](../PROGRESS.md)。TypeScript专属import与项目解析按后续依赖完成。

[imports.module.js](../examples/imports.module.js)展示side-effect、default、named、namespace、字符串导入名以及缺失/显式空属性。native CLI的`parse examples/imports.module.js --summary --source-type module`已实际返回49nodes、0diagnostics；这里读取并解析源码，文件resolve/执行属于后续程序阶段。

## 语法与上下文

支持side-effect、default、named、namespace、default+named、default+namespace、空named list、trailing comma、IdentifierName/string ModuleExportName及显式alias。`import`后的`(`和`.`沿用既有dynamic import/import.meta路径；static declaration只在Module最外层语句列表允许。Script/CommonJs与block/function/arrow/method/static block、if/loop/label等位置需要明确诊断并保留后续语句恢复。根语句列表显式传递许可参数，其余入口默认关闭，避免新增持久Context/GrammarFrame状态或根据源码猜测目标。

标准`with { ... }`attributes保留键/字符串值、顺序、raw与cooked语义及完整declaration span。允许with前LineTerminator；无attributes与显式空`with {}`必须可区分。重复键按canonical值检查，IdentifierName与quoted/escaped等价键不能绕过；非字符串value、缺失冒号/分隔符/闭合符须有精确诊断。`from`、`as`、`with`的结构keyword不能用转义伪装，imported IdentifierName与local BindingIdentifier分别按其角色检查。

`source`/`defer`作为普通binding的现有含义须保留，phase proposal与旧`assert`属性由P2-05.04锁定版本和开关；P2-05.02不得将这些候选形式静默接受成已经实现的提案。module source保留JS UTF-16 cooked单位与原始字节，不在parser做路径normalize、文件读取或执行模块。跨声明import/redeclaration/引用的scope义务属于P4；本项负责clause形状和attributes局部规则。

## 数据布局与打印

Schema18追加ImportDeclaration73、ImportDefaultSpecifier74、ImportNamespaceSpecifier75、ImportSpecifier76、ImportAttribute77，保留已有kind IDs。specifier/attribute使用共享source-order range，source为StringLiteral子节点。ImportDeclaration使用固定五word共享extras记录，hot槽保存记录起点、attributes存在位及为零的保留metadata；typed字段为specifier range、source ID与`#valtype ImportAttributes`。`Absent`与`Present(empty range)`分别表示缺失和显式`with {}`，内联值enum保持存在性，实际C审核为12B，parser的ParsedAttributes为16B；HotNode16B、Span8B与NodeData48B保持原布局。完整保存的投影函数体没有直接malloc；decode/helpers、scratch扩容、RC与完整调用链成本仍由动态性能验收负责。

specifier/attribute自身使用直接ID槽，不分配独立成员对象或clause数组。Name与Binding复用已有角色；unaliased named import的两个语义Identifier使用同一原始token span、各自角色，不重新扫描token。String ModuleExportName总要显式alias。读访问器、child_count/child_at、builder前置验证、树验证、完整consumer、参考adapter和pretty/compact printer须同时支持所有字段及None/empty差异。打印按原源顺序消费specifier/source/attributes间的注释，不能跨行破坏keyword组合或把注释丢到下一声明。

## 验收与性能

先从固定Yuku Git版本导出完整import源与snapshot，记录当前native失败基线；混有export/proposal/TS/binding的整源保留并登记依赖，不能切片后冒充原源通过。补充独立固定与组合期望，检查接受/拒绝、完整AST/roles/spans/raw/cooked、全部可选表策略、三个source goals、pretty/compact语义往返与fixed points。

恢复、NoIn/frame边界、严格binding、UTF-8/UTF-16、错误attributes、预算停止、事务回退和旧owner均要实际验证。canonical重复检查必须计入工作预算；未出现转义的名字/键尽量比较source views，必要的decode保持fallible并避免为所有普通specifier构造String。最终执行完整native debug/release与门禁、实际C/布局和成功imports语料的时间/内存，测量前冻结源码与二进制、结束后复验，再以证据决定DONE。构建并发限制与产品运行时数据分开记录，不能从静态C缺少direct malloc推导整个调用链零分配。
