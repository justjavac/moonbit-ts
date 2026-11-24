# P2-05.05 模块综合验收设计草案

本文件只准备下一项的输入与检查方式。P2-05.04 全部验收、记录并提交之前，P2-05.05 保持 TODO，不将设计文档计作功能完成。

## 输入与范围

以 P2-05.01～.04 已实现的 Script/Module/CommonJs、标准 import/export/with、动态 import/import.meta，以及独立版本化的 source/defer/assert 配置为输入。产品始终为纯 MoonBit native；各阶段直接共享现有紧凑 AST 和源码视图。

复验 `third_party/yuku_imports`、`third_party/yuku_exports` 和 `third_party/module_proposals` 的完整文件、许可和 SHA256。固定源按原始 upstream path 去重，同时保留每份既有注册、snapshot 与来源。已验收项在本项中重新接受组合检查，不能借用旧测试数量作为新执行证据。

混合 decorator/TS 源继续登记 P3；跨声明重复导出名、未声明 local export 和 import/redeclaration 冲突继续登记 P4。保留完整源及依赖，不切片，不将这些义务从最终语言范围中删除。标准引擎对照选择没有上述未实现依赖的完整输入。

## 需要新增的组合检查

| 检查 | 具体责任 |
| --- | --- |
| 固定源注册总表 | 标准、已启用提案、明确负例、P3/P4 依赖四类输入都有版本、完整 bytes 和实际接受/拒绝结果；同一源的配置差异显式记录 |
| 模块混合模型 | 同一个 Program 中组合静态 imports、exports/reexports、动态 imports/meta、function/arrow 和 class islands；期望来自独立模型，不读取 parser/builder 的实际输出生成期望 |
| 全字段比较 | 检查 Program Lang/goal、phase、属性句法与空 clause、NodeSlot 缺失/child0、所有 ordered edges/roles/flags、原始 UTF-8 byte spans、字符串 raw/cooked、comments/tokens |
| 上下文组合 | 三种 goals、四种 Lang 请求、collector/parens 策略、strict/NoIn、Await/Yield、new.target、super、field/static block 与各扩展开关；unsupported Lang 和预算停止仍保留 owning 元数据 |
| 打印往返 | Pretty/compact 分别做完整语义比较和 fixed points，覆盖 prefix 注释、ASI、匿名 default declaration、必要分组以及 assert/with 不同存在性 |
| 错误与恢复 | 完整混合错误源精确检查诊断及后续语句 anchors；预算、复合 checkpoint/rewind、旧 owning 结果、共享表与拒绝缓存不变量单独验证 |
| 期望自检 | 对混合 Program 的 phase、可选 source、属性句法、child order、角色和 span 修改期望，证明比较器确实拒绝错误 |
| 独立引擎 | 仅用 syntax/compile 检查标准完整输入；单独探测提案支持，既不执行输入，也不加载、link 或 resolve 模块 |

混合模型可复用已有独立 import/export/module 模型的期望节点，但必须独立计算拼接后的 UTF-8 byte offsets、Program span、body 顺序及唯一名称；不能拼接实际 AST，再把它当成 oracle。先使用少量能区分上述错误的固定组合，再扩展确定性组合与变异。

## 原生语料与证据

建立成功的综合 Module 语料，覆盖标准静态/动态/导出与 function/class 组合。重复组的局部 binding、导出名称和 namespace 唯一；default export 只在文件级 prefix 中出现一次。标准配置与启用提案的配置分开记录，不能把两者混成相同吞吐口径。

语料规模、节点数、属性/phase 分布和打印结果先经 native 测试证明；节点公式由独立语法计数核对，不能只使用人工估算。采用既有计时和独立进程内存入口，保存实际源、完整消费、core/消费释放/打印/批量边界、两轮与未裁剪原始 samples。

功能和工具检查通过后，冻结完整输入、当前工具链、生产源与实际可执行/C 文件；测量结束逐项复验，再更新文档和进度。所有失败保留独立原件。跨语料 median 不构成优化收益；CPU、动态分配/RC、tails、释放后页面残留和跨系统结论按 P8 的实际证据验收。

## 结束条件

固定/生成/恢复/事务与独立引擎检查、完整 native debug/release、当前 mbti、实际 C/ABI、综合语料时间/独立内存、测量期指纹及进度一致性均通过后，P2-05.05 才可 DONE，随后关闭 P2-05 父项。G2 仍需 regexp 和其余完整 JavaScript 子项，P3～P8 与跨系统门禁继续保持实际状态。
