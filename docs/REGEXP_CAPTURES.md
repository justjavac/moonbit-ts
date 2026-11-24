# RegExp captures、名字与互斥分支

P2-06.03 DONE；802双模式native、23项窄测试、2247固定/24576独立生成观察、37完整C、32400时间样本/36不同PID/721当前SHA与最终review通过，见[证据](evidence/P2-06.03.md)和[PROGRESS](../PROGRESS.md)。输入与结果沿用[REGEXP.md](REGEXP.md)的owning原生API；parser literal接入属于.07。

## 已实现行为

| 规则 | 原生行为 |
| --- | --- |
| Captures / 数字reference | source顺序计数，完整预扫描支持前向reference，Legacy超范围按Annex B处理，u/v拒绝 |
| GroupName / 命名reference | decoded Unicode scalar相等，始终应用Unicode escape/name规则；支持forward references，不做NFC |
| 名字角色 | 固定Unicode17 identifier_start/continue，支持raw非BMP和合法成对escape；空名字、非法角色与surrogate名拒绝 |
| Duplicate names | 同名组只有位于共同Disjunction的不同alternatives才允许；串联、祖先/后代、lookaround和零次量词不免除义务 |
| Modifiers | 完整2025 i/m/s enable/disable grammar，重复与交叉字母拒绝；嵌套不改变u/v字符模式 |
| 诊断 | InvalidName、UnboundName、DuplicateName、InvalidModifiers保留原始byte span，source UTF8错误与资源停止分开 |

无命名特性时不创建NameStore。有名字时使用scalar pool和hash候选链；hash碰撞仍完整逐scalar比较。每个alternative保存owner/parent/branch/depth整数，capture保存一个path身份，同名captures通过稀疏partition索引检查互斥。逆序path scratch在插入间复用；grammar与partition插入均为循环。

原生调用示例（调用模块时将`justjavac/ts`导入为`@ts`）：

```mbt nocheck
let source = @ts.SourceText(
  b"\\k<x>(?:(?<x>a)|(?<\\u0078>b))",
  file_id=@ts.FileId::from_index(0).unwrap(),
)
let input = @ts.RegExpInput(source, { start: 0, end: source.length() }, flags=64U)
let result = @ts.validate_regexp(input, max_work=10000, max_depth=16, max_captures=16)
assert_eq(result.status(), @ts.RegExpStatus::Valid)
assert_eq(result.captures(), 2)
```

两处声明的decoded名字都是x，处于共同Disjunction的不同alternatives；前向reference解析到同一canonical名字。Unicode property及v class仍依照当前后续任务状态处理。

名称读取、比较、alternative登记、ancestor走访、partition插入及pending reference收尾均计入work。资源停止保留已成功收费与预扫描capture数，释放不依赖剩余预算。Validation持有原始source/input和diagnostics；临时NameStore和frames在返回前释放。

## 独立验证与参考差异

生成器只从Named/Sequence/Choice模型及canonical spelling slots推导期望，不调用validator生成期待。2048结构模型、8192完整patterns、三模式共24576观察全部匹配native，capture count也逐项核对。固定2247项全部匹配，包含1824次capture检查。

Node24.1.0 / V8 13.6.233.10-node.16支持v、modifier和部分互斥同名组；固定2206个必需VM观察全部匹配。生成输入中22976个匹配，1600个由V8误接受：如`(?<a>x)(?:(?<b>x)|(?:(?<a>x)|(?<a>x)))`。前面的a与后面的a无共同互斥alternative，ECMA-262 2025 22.2.1.4要求拒绝。每个差异保留同名spelling IDs、两个分支path及native DuplicateName证据，零未解释差异；不能以VM输出改写规范期待。

白盒测试强制hash碰撞并核对完整相等；独立逐对path模型在32种登记顺序中进行512次登记和3840次pair比较。嵌套VM误接受另有12个模式回归及一个合法控制。192次modifier子集模式观察、Unicode/NFC、旧revision和work限额边界均已执行。

## 原生成本口径

当前release C最终审计通过37个完整定义（含time及memory/continuation）与MSVC sizeof断言：Frame16B、Engine104B、NameStore72B、Alternative/NameEntry16B、Capture/Reference/Partition12B、Split16B、Input24B、Budget24B、Diagnostic12B、Validation56B。sizeof不含runtime headers、map节点和backing capacity；最终测量C与审计SHA一致。

时间场景区分普通pattern、不同canonical名字/reference、同名组的互斥alternatives；三模式、1/32/1024 groups、两轮分别保存core及完整观察/释放的300原始samples和median/p95/p99，共32400samples。源生成/载入与input创建在计时外。1024组u的core两轮：plain4.53115/4.45730ms、unique4.96980/4.89695ms、duplicate1.89740/1.76175ms；语料字节与grammar不同，分别作为回归基线。重复名work随1/32/1024组为153/2636/81996。

内存场景实际使用36不同PID，确认保留/释放的Validation数量；NameStore是临时workspace，PeakWorkingSet包括瞬态峰值和fixture构造，OS残留页不等于存活对象或泄漏。原始input由q后真实读取保留覆盖全部OS快照。六个PID的范围：16384个小结果的private增量2184–2284KiB，释放后404–472KiB；1024组/64结果的unique与duplicate residual分别172–380KiB与188–268KiB。各轮数据与范围见证据；动态CPU/RC/allocator和跨系统继续P8。
