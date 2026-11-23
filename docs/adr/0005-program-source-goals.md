# ADR-0005：Program拥有语言与源目标元数据

状态：Accepted（设计决定；实现与C/测试/性能验收由P2-05.01完成）。日期：2026-11-23。

## 背景

现有Lang/SourceType定义在parser，ParseResult记录它们，Program仅保存body。裸Tree或外部from_tree组装不能确认目标一致；unsupported/budget的owning空树也丢失这部分语义。Module/Script/CommonJs在strict、Await、return/new.target与后续import/export上有不同许可，跨API传播时需要明确同一公共类型。

## 决定

Lang与SourceType移到公共ast包；parser和根facade重导出同一owner，不复制相似enum。Program typed projection保存body、Lang和SourceType；第三hot word用低2bits保存Module0/Script1/CommonJs2，接着2bits保存JavaScript0/Jsx1/TypeScript2/Tsx3。拒绝source-goal值3和其余保留位。默认JS/Module仍为zero，保持原节点IDs；AST schema递增，物理尺寸必须由当前生成C实际验收。

Builder::program显式参数默认为JS/Module；parser所有成功与owning empty-tree路径传入请求的语言/goal。Tree提供checked metadata访问器；ParseResult.from_tree以root metadata为默认，显式不一致是结构AstError，不返回目标相互矛盾的结果，也不复制重写整棵Tree。资源管理profile仍为独立ParseResult/parser选项，当前不会为其扩展Program字段。

打印器检查根语言；当前JS输出拒绝TS/JSX/TSX roots，保留source goal并沿用此前正确的strict/directive行为。所有固定/独立模型adapter先检查内部root与ParseResult一致，再投影ESTree的CommonJs为script；参考格式不改变真实目标。

## 取舍与实施

相比把metadata放在Tree额外fields，hot保留槽不增加持久对象或结构字段；相比重复enum与根据body/import推断，统一owner和显式root支持错误结果与外部builder。代价是NodeData.Program与from_tree的schema/API迁移，必须更新完整consumer、validator、打印器、固定/独立模型和native tests，并核对当前C、原生时间与内存。from_tree的结构错误不改变parse的语法诊断值合同；parser已知正确的owning空树内部adoption显式处理结构成功。

CLI沿用现有扩展名默认与显式覆盖，模块配置/resolver属于P4/P7。Source goals现在已有部分正确grammar行为，基线必须把这些与新增metadata检查分开；完整imports/exports/proposals和TS语法继续各自阶段。该记录不表示G2或跨系统验收完成。

相关决定：[0001](0001-native-ast-layout.md)、[0004](0004-native-parser-contract.md)。实际证据：[P2-05.01](../evidence/P2-05.01.md)。
