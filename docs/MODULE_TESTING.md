# P2-05.05 模块综合验收合同

状态：P2-05.05验收完成，2026-11-25，基线7cefdbd0c4a4bcc78e34761d5241255a614559a3。776双模式/20commands/205完整C、16完整固定源/1890distinct mixed、12000samples/12PID、两期1240与1256 SHA/812跨期native输入及最终机器审核通过，真实记录见docs/evidence/P2-05.05.md。P2-05父项5/5 DONE；regexp/full JS/TS/P4依赖及跨系统继续后续任务。

产品为纯MoonBit native。模块解析不resolve、link或执行输入；AST/source视图与消费、printer在同一原生进程内工作，Node仅用于独立compile-only参考。

## 固定源

统一imports/exports/proposals中的全部原始文件注册。以固定commit和upstream path去重，同时核对重复文件bytes/SHA256及snapshot一致性；保留各注册路径、原因和依赖。独立复验许可证、规范与源文件原件，生成本项注册总表，不改写旧manifest。标准、提案、原始非法、P3/P4依赖分别有完整实际观察；依赖源仍执行当前native parser并保存结果，不能把当前接受/拒绝说成依赖已通过。

对已支持完整源检查三种goals、三个profile（off/TC39/Yuku）、collector/parens策略、完整AST与原始UTF-8 spans。明确负例检查原生拒绝、诊断合法及恢复不变量，不要求不同parser恢复树相同。P3 decorator与P4跨声明绑定义务保留完整源与required task。源相同而配置不同的接受结果分别记录。

## 独立混合模型

模型只依赖独立源/JSON生成器、UTF-8 writer与本地期望，不依赖parser、builder、lexer或codegen。每个混合Program组合静态imports、local export/reexport、default expression或function/class declaration、动态import/meta与函数/arrow/class islands。片段按独立期望拼接；偏移按原始字节长度平移，Program覆盖完整输入，body按拼接顺序展开。不同片段的binding/export名称安排在互不冲突的命名范围；不从实际AST创建期望。

补少量手写完整island片段覆盖Await/Yield、new.target、super、NoIn、field/static block、prefix注释与ASI。标准和提案明确分开；TC39 source仅允许一个AssignmentExpression及无属性的单binding，Yuku options/attributes不能标成TC39通过。对全部有效mixed源复验字段、角色、flags、ordered edges、可选NodeSlot、属性缺失/空with/空assert与raw/cooked字符串；collector开启时验证tokens/comments，关闭时验证无保留表。

三goals的模块顶层限制、四Lang请求（未实现Lang明确拒绝且保留owning元数据）、独立扩展开关和两种parens策略都有实际执行。Pretty/compact各做语义往返及fixed point。修改独立期望中的phase、可选source、属性句法、节点顺序、角色与span，证明比较器拒绝错误；正确原件仍可通过。

## 恢复、事务与预算

完整混合错误源覆盖静态/动态/导出错误和context岛；精确检查诊断与后续合法声明/表达式anchors。工作、节点和深度停止保持owning源、Program目标与配置元数据。复合checkpoint/rewind恢复共享表、collector、上下文和拒绝缓存，已消耗工作与nonce不回滚；旧owning结果不受后续解析影响。确定性原始字节变异测试推进、合法spans与恢复，不把变异语料当性能吞吐输入。

## 原生语料与结束条件

新增成功的标准与启用提案mixed语料，各重复组binding和导出名唯一，default export仅文件级一次。独立语法节点公式与实际native树双向核对，打印往返先通过。记录当前工具链指纹、完整debug/release、本项固定/生成/恢复/事务/引擎检查、三份实际C单元和ABI，随后冻结源/工具/语料/可执行及C文件。

沿用五种明确边界、collector off/on、三规模、两轮每轮100个未裁剪timing samples，并以六个不同PID记录retained/released内存。所有失败保留新原件；测量结束逐项复验输入指纹，再更新文档和进度。标准与提案分别报告，不比较不同语料推导优化收益；动态CPU/allocator/RC、长尾及跨系统结论继续P8。

全部实际命令、数据与最终机器审核通过后.05才能DONE，随后关闭P2-05父项。P2-06 regexp、G2其余义务及P3～P8保持实际状态，goal完整范围不变。
