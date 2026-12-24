# JS native 预算与 owning 生命周期

解析预算控制单次调用的存储和工作量。解析结果持有各自的源码视图、AST 和诊断，调用方可以跨后续调用保留它们。

## 入口限额

`@ts.parse`和`@parser.parse`提供以下独立限额，默认交付后端为native：

| 参数 | 计量 | 默认值 | 有效范围 | 停止诊断 |
| --- | --- | ---: | --- | --- |
| max_nodes | 当前未发布AST节点；undo journal也受该上限约束 | 1000000 | 1～268435455 | NodeBudgetExceeded，2001 |
| max_extras | 当前共享UInt32 child/payload words，包含Program列表 | 4000000 | 0～536870911 | NodeBudgetExceeded，2001 |
| max_scratch | parser逻辑live记录及regexp的剩余额度 | 1000000 | 0～268435455 | ScratchBudgetExceeded，2003 |
| max_work | 预付source bytes、消费/探测/重放与语义查表工作 | 10000000 | 非负Int32，执行需大于source.length | WorkBudgetExceeded，2002 |
| max_depth | 活跃语法递归和regexp帧的共享深度 | 128 | 请求必须≥1，有效native上限128 | WorkBudgetExceeded，2002 |

零nodes/work/depth和非法storage范围在创建scanner之前返回结构化资源失败。真正的空源允许nodes=1、extras=0、scratch=0、work=1、depth=1。失败返回constant-size owning空Program、RECOVERED和source-valid诊断；真正空程序没有RECOVERED。尚未支持的语言仍先按UnsupportedLanguage返回。

这是逻辑限额合同。Array容量、Map内部容量、对象头、源文本、诊断/token/comment输出、宿主C调用帧与allocator驻留页都有各自成本，不能把max_scratch当作RSS字节上限。实际OOM遵循native runtime行为。AST的容量提示受对应限额限制；增长检查发生在存入新记录之前。

## 共享 scratch

parser计入scratch、quasi_scratch、labels、legacy_directives、parameter_scratch、parameter_slots、class_private_slots、groups、rest_commas、cover_errors、parser checkpoint marks和rejected-arrow slots的当前长度。一个嵌套子生产式同时占用外层记录；truncate/rewind恢复长度后可以重新使用额度。拒绝缓存增长时，先计入旧数组与新数组同时存在的逻辑槽位，再建立新表。错误class尾部恢复的局部control-paren栈由有效depth上限128约束，未进入这些共享可复用表的计量。

例如`f(a,tag\`x${[b,c]}\`);`需要同时保留外层参数a、quasi和数组元素，scratch=3停止，scratch=4通过。`async(a=1);`的失败arrow候选产生8个scalar rejection slots，之后的正常call还需要一个参数记录，scratch=8停止、scratch=9通过。

regexp得到`max_scratch - parser当前live记录`。其active grammar frames、canonical scalar pool、name entries、hash bucket entries、alternatives、captures、partitions、partition child-map entries、references和反向path scratch共享这个余量。Pop/truncate后的逻辑长度释放额度；generated属性表作为共享常量处理。scratch stops是RegExpCode::ScratchLimit（24），parser转为2003并保留`[Number(总max_scratch), Number(24)]`及原pattern byte span。独立`@regexp.validate`也接受max_scratch，native默认/上限为268435455。

## 单调工作和事务

源长度在scanner创建前预付，覆盖一次完整向前扫描。Scanner::scanned_bytes单调记录实际扫描的bytes，包括trivia、checkpoint后的重扫和contextual rescan；cached peek/next及EOF复用不增加byte work。超过预付source长度的差额进入Context的非回滚lexical ledger；原有token步骤、拒绝缓存lookup/probes及名称/属性/partition遍历继续按原有规则收费。首次正常扫描不会重复收费。

不知道下一个token边界之前，单次有界扫描可以先完成，再检查累计超额是否可支付；输入预付保证这段扫描有明确源范围。收费失败不会将已有steps清零，rewind不重置scanner或Context的已计费byte计数。这个限额约束明确的工作单位，不是CPU周期或每条C指令的精确计数。

同步checkpoint保存scanner、未发布AST frontiers、诊断长度和grammar frame。失败先完整preflight各owner，再rewind/truncate；诊断的unused payload引用被清除，所有IDs和列表仍须通过原有结构校验。已耗work、各owner nonce和仅含offset/context的rejection cache不会回滚。资源停止不写入语法拒绝缓存。终止资源失败丢弃整个未发布Context；它不是可继续使用的parser会话。

## owning 结果

已发布Tree及SourceText不共享可写parser frontiers。后续停止、另一次parse或source.revise不修改原Tree、token/comment记录及解码identifier view。NodeRef仍按原file/generation和实际node bounds解析；未发布的provisional整数ID不能跨rewind保留使用。Checkpoint nonce的单次消费/foreign/latest规则保持。

打印入口拒绝RECOVERED Program；预算失败不会输出空成功代码。UTF-16显示坐标仍由LineMap从byte span转换，限额不改变源码区间的半开byte语义。

## native CLI 与实际示例

parse/print均支持`--max-nodes n --max-extras n --max-scratch n --max-work n --max-depth n`，非负十进制参数和native storage范围在打开文件前验证。零限额交由parse返回资源诊断；usage错误退出2，语法/资源错误退出1。扩展profile的默认值和source-goal选择沿用原合同。

`moon run --release --target native src/examples/limits` 演示解析器和正则表达式如何共享暂存预算。
