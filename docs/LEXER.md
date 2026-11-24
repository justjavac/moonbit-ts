# 词法边界、UTF-8 校验与源码坐标

本文件落实 P1 的 scanner / parser 契约。当前已完成 vocabulary / Unicode 分类、共享严格 UTF-8 解码、SourceText / LineMap、trivia、identifier、数字、字符串、标点、regexp、template、JSX 与 bounded checkpoint。

## UTF-8 区域责任

SourceText 保留原始字节和来源版本，构造不做隐含校验，也不做 Unicode / 换行归一化。正常完成的 scanner 入口校验全部 consumed regions；语法预算提前停止的 parse 返回预算诊断，不代表未消费后缀已完成 UTF-8 校验。调用者需要先验证整个文件时，显式执行 SourceText::validate_utf8。

| 区域 / 入口 | 校验责任与实现 | 费用边界 |
| --- | --- | --- |
| SourceText::SourceText | 只取得 owning view；不声明已验证状态 | 不做 O(N) 预扫描 |
| 显式 validate_utf8 | 遍历所有字节，ASCII 直接通过，其他字节使用 source.decode_rune；首个错误返回 byte offset | 全扫描计入这个入口，不替代默认 lexer 的已登记工作 |
| trivia / BOM / hashbang / comments | 所有跳过的非 ASCII byte 都按严格 decoder 校验；comments=Skip 只省保存表 | consumed 扫描与校验计入 lexer / parse |
| identifier / private identifier | 非 ASCII 原字节用 decoder，再查询 Unicode ID_Start / ID_Continue；escape 文本单独按 grammar 解码与保留标记 | 原字符校验与 escape 分类在 P1-04 的 lexer 工作中计时 |
| numeric literal | ASCII grammar 扫描；非 ASCII 终止/错误字符仍由当前或随后 scanner 步骤校验 | P1-05 不靠提前转 String 执行隐含校验 |
| string / template | 逐消费区间校验 source UTF-8；escape 生成 cooked UTF-16 code units，与 raw 合法性分开 | P1-06 / P1-08 原扫描计入 lexer，按需 cooked 解码单独记录 |
| regexp / flags | 正则 raw body / class / escape 的源字节由扫描器校验；pattern grammar 在 P2-06 完成 | P1-07 词法与 P2 grammar 分开计时 |
| JSX tag / text / attribute | text 或 attribute 中被跳过的 Unicode 也要严格校验；entity 解码与原文不同 | P1-09 保留 raw，cooked / entity 费用明确登记 |
| SIMD / bulk skip | 只在明确的 ASCII 区间直接跳过；碰到非 ASCII 回到已验证标量路径，或使用经过差分的融合校验 | P1-12 / P1-13 计入整段复制、边界与校验成本 |
| LineMap | 自己扫描 owning snapshot；Reject 报第一处坏 byte，Replace 按单个坏 recovery byte 计一 U+FFFD unit | 按需构建 / 查询，默认 parse 不构建索引 |

当前 SourceText 没有“已验证”缓存或 proof 类型；后续如果加入，必须与不可变 bytes / generation 绑定，并用实际入口测量证明没有遗漏校验。不能因为字节属于注释、unused body、tagged template 或 skip 模式就跳过源编码合法性。

完整登记范围与后续 parser / semantic 责任见 [LEXER_CAPABILITIES.md](LEXER_CAPABILITIES.md)；native coverage 保留手写 / generated / harness 分组，并与实际源码 digest 核对。

P1-03 的 peek 以 Bool 和内联 Token 字段缓存结果。首次 peek 完成实际扫描并更新 collected tables；重复 peek / 后续 next 不重复扫描，logical position 在消费前保持原值。EOF 与失败诊断同样只收集一次。P1-07 保存当前 token 的 LexicalGoal、token / diagnostic bases；显式修改 pending goal 可替换当前 token，省略 goal 沿用缓存。P1-10 的 checkpoint 同时保存物理 cursor、logical peek、latest token / goal / bases、line-start / EOF 状态和各表长度。

## Checkpoint 与表的生命周期

Checkpoint 是 owning inline value，保留 scanner / source；ScannerState 只保存固定大小状态与三张表的有效长度。Scanner 首次 checkpoint 才创建 active marker buffer，marker包含唯一nonce、physical cursor和rescan_start标记，没有回指owner，避免引用计数环。max_checkpoints默认128，非正数禁用；nonce单调递增且不因rewind回滚，避免stack depth复用造成ABA。

rewind 消费指定 handle 及所有 younger handles，恢复全部词法状态并 truncate tables；discarded diagnostics 使用共享空占位释放其 payload，不扫描、不解码、不复制表。commit 必须是当前最新 handle，只结束事务而保留结果。ForeignScanner / Expired / NotLatest / LimitExceeded 都是 checked 错误，失败不改变有效状态。

rescan 的 raw frontier 为常规 token start，重放 trivia 时为 last_start；frontier 之后的 checkpoint 失效，更早的不可变 prefix 保留。调用者在 speculative scan / mode change 前保存状态，不能在已扫描 token 被重写后恢复包含旧 token 的表前缀。嵌套 template / JSX parser 使用显式 lexical goals，checkpoint 不增加隐含 nesting stack。

Parser已消费当前Div punctuator时，使用`Scanner::checkpoint_current(current)`建立显式复合事务。仅最新、已消费、无token-level诊断的regular-goal Slash/SlashEquals/RightBrace登记可恢复raw start；rewind从已有ScannerState.peek_token恢复这唯一的token槽，之前trivia和诊断前缀仍不可变。不复制任何表，不额外扫描。普通checkpoint、pending/stale token的fallback及trivia replay仍按上述失效规则执行；失效祖先一定同时丢弃其descendants。该入口保留原始Token值、goal、table/frontier、owner/depth/nonce规则，并与parser/AST预检一同使用。

保存的 Token 值、owning source views、CookedText / units 不依赖表槽位，回滚后仍有效。tokens / comments / diagnostics 返回 live table view；需要 immutable snapshot 时先 to_owned。固定 SourceText generation 与 options 由 owner 绑定，不在 rewind 时替换。

source.decode_rune 是唯一共享的严格 decoder：valid scalar 返回 1～4 的 width；malformed / overlong / surrogate / overflow / truncated 返回 width=1、U+FFFD、valid=false；offset <0 或 ≥ length 返回 width=0。正常扫描循环在非 EOF 时调用并推进，诊断保留坏 byte 范围。Unicode 属性查询接受已解码 scalar，不代替 UTF-8 解码。

## Numeric literal

scanner 保留十进制 / fraction / exponent、binary / octal / hex、separator 和 BigInt 的原始 byte span，不提前生成数值 String 或宿主整数。separator 必须处于同一个 digit run 的两个有效数字之间，不能跟在 radix prefix、decimal point、exponent marker / sign 后，也不能连续或结尾。DecimalIntegerLiteral 的 `0` 不能接 separator；BigInt 不允许 fraction、exponent 或多位前导零。

Annex B `00` / `077` 保存 LEGACY_OCTAL，`08` / `009` 保存 LEGACY_NON_OCTAL_DECIMAL，二者的整数段不能含 separator。legacy octal token 在 `.` 前结束，`077.5` 扫描为两个数字；非 octal 前导零形式可继续 fraction / exponent。Module parser 拒绝两种 legacy 标记；完整 strict directive 上下文在 P2 接入。合法普通数值已接入 P0 AST / raw printer，BigInt AST / grammar 在 P2 扩展，目前 parser 显式诊断 UnsupportedSyntax。

数字后直接出现 IdentifierStart、DecimalDigit 或 Unicode escape 时，返回 Unknown + InvalidNumber（diagnostics v3，稳定 ID 1011），回收到标识符尾而保留后续 delimiter。Unicode suffix 使用严格 decoder 与 ID_Start / ID_Continue；未消费的坏 byte 留给随后的 scanner 步骤诊断。单个非法数值只登记一次 InvalidNumber，peek / next 不重复。Token::is_valid 检查结构范围，不代表 Unknown spelling 已通过语言规则。

## String 与 cooked 值

scanner.string 使用内联 LiteralEscape 检查 escape，普通 raw ASCII 不调用 escape decoder。支持 simple / identity、hex、fixed / braced Unicode、Annex B octal / non-octal decimal 和四种 line-continuation 形式；quote 与 source UTF-8 单独校验。unescaped LF / CR 返回 UnterminatedString 并保留后面的 newline / token；U+2028 / U+2029 是合法 raw string 内容。非法 escape 返回 Unknown + InvalidStringEscape（稳定 1012，diagnostics schema v4），坏源 byte 返回 InvalidUtf8。

字符串 `\0` 后面没有 DecimalDigit 时是 null escape；`\08` / `\09` 是 legacy octal `\0` 后接普通 digit，`\8` / `\9` 是 legacy non-octal escape。octal 首 digit 0～3 最多三位，4～7 最多两位；flags 交给 Module / strict grammar 检查。完整 strict directive 在 P2 接入。

按 [ADR-0002](adr/0002-cooked-utf16.md)，CookedText 是封装 Array[UInt16] 的单字段 newtype，单位数据在实际 native C 为 uint16_t。Token::string_text 与 source-local CookedStore 提供按需解码 / span 缓存 / 内容去重。公开 units view 只读且拥有 buffer；存储内部发布后不再修改。解码允许任何合法 escape 产生的 surrogate code unit，不通过普通 Unicode String API，且仍拒绝 source UTF-8 编码的 surrogate。ASCII 直接追加 unit，astral scalar 拆成 pair。

同一 raw span 命中缓存时复用值，不重新解码；不同 spelling 首次解码后按 code-unit 内容 intern。失败不污染缓存，source.revise 使用独立 Store。默认 scanner / parse 不建这个表，按需 CPU / allocation 与后续完整 lexer 基准分别登记；该缓存没有跨文件无界增长。

## 标点与 regexp goal

59 个固定拼写标点从 schema 生成 lead-byte 分支并最长匹配，`?.` 的 lookahead DecimalDigit 限制同样生成。Hash 固定拼写由 utility 识别，正常 `#` 入口遵循 private identifier grammar。Module 的 `<!--` / `-->` 在禁用 Annex B comments 后成为正常标点与 identifier 序列；语言错误由 parser 检查。

Div / RegExp 由 caller 对 next / peek 显式选择。regexp_scan 是纯值 reader，不分配 pattern / flags String，检查 slash / class / escape / line terminator 并校验 consumed UTF-8。body 中坏 UTF-8 记录首个 byte，后续 consumed byte 仍检查；flag run 外的坏 byte 留给下一扫描步骤。flags 收完整 IdentifierPart run，然后检查 d/g/i/m/s/u/v/y、重复、escape 与 u/v 冲突。稳定诊断 1013 / 1014（schema v5）区分未关闭 literal 和 flags 错误；pattern grammar 在 P2-06 验收。

rescan_regexp 只接受当前最新 Slash / SlashEquals，保留之前 trivia，只替换当前 token 与 token-level diagnostics，释放被丢弃的诊断 payload。已消费 token 的 physical cursor 更新到 regexp 尾部；pending peek 的 logical cursor保持原值，后续省略 goal 的 next 消费替换后的 token。显式 peek(goal=Div) 可反向重新解释 pending regexp；EOF / 过期 / 错误参数不回跳也不改表。Checkpoint 的 raw-prefix 失效规则同样应用于此入口。

RegExpParts 的 pattern / flags 是 owning byte views，mask 使用独立 REGEXP_* 位，不挤占 Token flags。Token::regexp_parts 独立验证可伪造的 raw spelling，检查 source encoding与 flag run 后提供视图；不把 pattern 标记为已通过完整 regexp grammar。

## Template 区域与值

template_scan 按 opening backtick / substitution-closing brace 扫描，返回 Head / Middle / Tail / NoSubstitutionTemplate，保留全部 source bytes。TemplateTail 目标处理 `}` 续段；RegExpOrTemplateTail 同时支持 slash regexp 和 `}` 续段。嵌套 object / block brace 与 template 由 parser 选择目标，scanner 没有推断 stack。rescan_template 复用 P1-07 当前 token 替换规则，pending logical cursor / 前置 trivia 保持。

source 字节、TV 和 TRV 分开：source view 不改 CR / escape；TV 解释合法 template escape / continuation，TRV 保留 escape 拼写；二者都将 source CR / CRLF 归一到 LF。`\r` / Unicode escape 产生的 CR unit 不再归一。INVALID_ESCAPE 表示 tagged cooked undefined（None），不是 source encoding 或 delimiter 错误；所有 consumed raw UTF-8 仍检查，未关闭 template 产生稳定 1015（diagnostics schema v6）。完整 untagged / tagged AST grammar 在 P2 验收。

Token 的三个 template value API 独立验证 span / delimiter / role 与 UTF-8，不信任可伪造的 flags。CookedStore 的 16 B CookedKey 包含 source-local start / end、token role 和 value flavor；字符串 TV、template TV、template TRV 分别缓存，equal UTF-16 内容共用 intern 值。合法 None 可缓存，checked 失败不入表。token_count 计这些不同缓存槽位，value_count 计实际 unique unit buffers；存储的 source generation 与 lifetime 契约不变。

## JSX 模式与 references

七种 LexicalGoal 已接入。JsxTag / JsxAttribute 的 quote 使用 literal backslash / newline，保存独立 JSX_ATTRIBUTE bit（2048，token schema v3 / mask 4095）；普通 JS string API 不消费这个角色。Unicode / hyphen 名称保留为 JsxIdentifier，raw-name API 独立验证 escape / encoding / 位置。Tag delimiter 单独消费，完整 member / namespace / generic / JSX grammar 在 P3 解析。

JsxText 不执行 trivia skip，保留 whitespace、comment-like text 与 BOM；`< / {` 为边界 token，裸 `> / }` 是稳定 InvalidJsxText 1016（diagnostics v7）。目标切换保存 pre-trivia start / line-start / comment / diagnostic bases，并在 text 或 script-trivia 规则变化时重放；pending EOF 若跳过 raw whitespace、HTML comment 或 hashbang，也能按新的目标恢复为 text / tag token。Div / RegExp 常规 rescan 继续保留同一前置 trivia。

XHTML named references 固定 253 项，numeric 采用 decimal / lowercase-x hex / semicolon，超范围与 unknown reference 保持 raw；native reader 不分配 entity String。所有 raw encoding 严格校验，numeric surrogate reference 的 decoded unit 与 source UTF-8 surrogate 区分。公开 text / attribute APIs 解码到 UInt16，保留 whitespace / backslashes；P5 负责最终 JSX child whitespace lowering。缓存 flavor 3 / 4 分离 JSX text / attribute 与其他 literal，失败不缓存，owning view / generation 契约不变。

数据与 MIT notice 在 third_party/jsx_entities，维护 TSV 与 generated byte matcher 可通过专用 .mbtx 校验。Source / input / license SHA256 已固定，不能以浏览器 HTML5 的容错语义代替 JSX/XHTML 规则。

## Native ASCII bulk 与 SIMD

P1-12 提供独立 Scalar / Simd policies，当前默认 Scalar。十种 AsciiRegion 覆盖 identifiers、horizontal whitespace、line / block comments、single / double JS strings、JSX names、text 和 quoted attributes。每种 mask 都拒绝全部非 ASCII bytes，且在各自的 escape / entity / delimiter / line boundary 停止，回到已有 reader；numeric / regexp / template 纯 value readers 保持原路径。

Simd 的 scalar preflight 先确认 source-dominant run：max(512, source.length()/8) 个安全字节。满足且后面还能处理完整 block 时，self.bytes.to_fixedarray 为这个 owning view 实际复制一次；短 run / short file 不准备。向量只 load end-cursor≥16 的 block，拒绝 lane 使用 ctz，尾部复用同一 scalar predicate。原 source UTF-8 仍逐 consumed 区域验证，没有因准备了 bytes 就标记为全文件已验证。

private SIMD cache 仅依赖固定 source generation，不属于需要回滚的 lexical state。Checkpoint 仍为 104 B / ScannerState 80 B；rewind 不清空已准备 cache，new Scanner / revised Source 使用独立 cache。simd_prepared_bytes 观察额外 FixedArray payload，runtime header / allocator / peak RSS 与 tables 由后续内存基准测量。

固定 Native lane / tail / UTF-8 / tables 差分与 expanded raw fuzz 已接入；压力基准包含新 Scanner 构造、全扫描、tables、结果读取和释放。JSX 的收益同时包含 ASCII bulk 替代逐字节 decoder 的效果，不能全部归因于 SIMD。正式普通语料与默认策略在 P1-13 验收。

## Native 容量与默认策略

P1-13 增加 token_capacity / comment_capacity 的明确预留，默认 0、负数按 0，关闭表不预留；容量 getter 为实际元素容量，回滚后不缩减。普通语料的 token 密度、comments / literal 长度不同，bytes/8 hint 不能作为统一默认。完整扫描的 profile 在计时外观察 capacity transitions；token copy 按 16 B、comment copy 按 12 B ABI 建模，多个 comment 在一次 next 内可能有未观察到的中间增长，因此不称作动态 allocator event 数。

[ADR-0003](adr/0003-native-lexer-policy.md) 固定默认 Scalar、显式 Simd / 容量、按需 cooked Store。八个 source-text workloads（含真实 JS / TS）、相反顺序、完整 supplied goals、decode / cache与独立 native 内存有原始证据；RegExpOrTemplateTail 另用同一字节语料测量。source loading / goal-plan setup 在 lexer timer 外，scanner仍校验 consumed bytes，不能把结果称为 parser / checker / FFI 成绩。

内部 rescan 使用 Bool 和已更新的 inline peek_token，不为 pending goal replacement 建临时 Some(Token)；公开 rescan APIs 仍按原 Option[Token] 契约返回。actual C 保存无直接分配的内部函数以及公开 Option 结果的分配边界，完整固定 / raw fuzz / source corpus 重验。

## Byte / UTF-16 坐标

AST、Token、Comment、Diagnostic Span 保持半开 byte 区间，且相对 SourceText view。Unicode String 的 UTF-16 code-unit 数与 byte 数不同：astral 字符 4 bytes / 2 units，BMP 通常 1～3 bytes / 1 unit。raw escape 的多个 ASCII 字符仍占各自的源码列；cooked 字符值不会改变诊断的 raw span。

LineMap 构建保存每行的 byte / 全局 UTF-16 prefix，以及每约 256 bytes 的 scalar 边界检查点。position(byte_offset) 二分选行和检查点；byte_offset(line, column) 二分 UTF-16 检查点后扫描至目标，拒绝 UTF-8 scalar 中间 byte 或 astral surrogate pair 的中间 column。随机查询只扫描一个稀疏区间，避免在 minified 长单行上反复重扫前缀。Source.revise 后旧 LineMap 继续拥有旧 view，新源单独建索引。

| 情况 | 明确行为 |
| --- | --- |
| 空输入 | 一行；EOF 为 line=0 / column=0 |
| BOM | 保留 raw 3 bytes，源码 UTF-16 offset / column 计 1 unit |
| CR、LF、U+2028、U+2029 | 各在其 source bytes 后开始新行 |
| CRLF | 一次换行、2 个 UTF-16 units；CR 与 LF 中间边界属于上一行 |
| 最后换行 | EOF 位于空的最后一行，column=0 |
| 下一行开头 | 使用下一行 column=0；上一行越过 terminator 的 column 被拒绝 |
| 非法 UTF-8 | Reject 报错；Replace 的每个坏 byte 边界可映射和回转 |
| U+0085 / U+180E / U+200B | 不作为 ECMAScript WhiteSpace 或 LineTerminator |

Position 是 4 个整数的值结果，LineMap 的持久数据仅为 owning source 与连续 prefix 表；没有每行 String 或坐标对象树。max_lines 是主动预算，超过返回 checked LineMapError；实际 runtime OOM 不假定可捕获。

## 可复现验证

```powershell
moon test --target native src/source src/lexer src/schema_test.mbt
moon run --release --target native --deny-warn tools/generate_lexer.mbtx --check
moon run --release --target native --deny-warn tools/verify_native.mbtx
```

Source 的编码 oracle 使用安装 core 的 UTF-8 encoder，对所有合法 Unicode scalar 核对码点 / 原字节宽度 / UTF-16 units 与截断行为。混合文本位置测试使用 core 的严格 decode（ignore_bom=false）计算原始前缀 UTF-16 长度，并逐 byte 检查回转。各任务的最终数量、命令与平台以 docs/evidence 的实际记录为准。
