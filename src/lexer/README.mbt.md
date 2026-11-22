# Native 词法定义与分类

词法 schema v3 固定 158 个 token kind、85 个关键词 / 上下文词、59 个标点和 12 个 flag，保留原型 ID 0～20。Unicode 标识符数据固定为 17.0.0；trivia、identifier、数字、字符串、标点、regexp、template、JSX 三种模式与 bounded checkpoint 已接入。

`TokenKind::id/from_id` 使用登记 ID，不依赖 native enum tag。`spelling` 返回固定的关键词或标点字节；Identifier、数字、字符串等内容来自 owning SourceText 的 span。`keyword(BytesView)` 比较精确的 ASCII 拼写，无需先构造 String。转义拼写必须先按标识符规则解码，再分类并保留 HAS_ESCAPE；转义关键词是否允许由 parser 的语法角色决定。

scanner 已识别 Unicode ID_Start / ID_Continue 与 `$` / `_` / ZWNJ / ZWJ，private name 保留 `#` 的原始 span；`\uXXXX` 与 `\u{...}` 按角色校验 scalar。`c\u006fnst` 返回 KwConst 并保留 HAS_ESCAPE，不能因分类成功就作为未转义语法关键字。`Token::identifier_text(source)` 按需提供经验证的 canonical UTF-8，private name 省略 `#`；无 escape 返回 owning 源 view，有 escape 分配解码字节，保留 Unicode 原字符且不做 NFC / NFKC。IdentifierError 的 offset 相对不含 `#` 的 name view，伪造 token 的 raw 拼写也会验证。

```mbt check
///|
test "native word and scalar classification" {
  assert_eq(@lexer.keyword(b"const"), Some(@lexer.TokenKind::KwConst))
  assert_eq(
    @lexer.keyword(b"constructor"),
    Some(@lexer.TokenKind::KwConstructor),
  )
  assert_true(@lexer.keyword(b"Const") is None)
  assert_true(@lexer.identifier_start(0x4e2dU))
  assert_true(@lexer.identifier_start(0x10400U))
  assert_true(@lexer.identifier_continue(0x200cU))
  assert_false(@lexer.identifier_start(0x200cU))
  assert_false(@lexer.identifier_start(0xd800U))
}
```

`properties` 返回类别位集：keyword、reserved、strict、contextual、typescript、identifier_name、literal、operator 与 proposal 等类别可组合。IdentifierName 角色可以容纳关键字拼写，变量绑定还需检查严格模式、await / yield 和语法上下文。source / defer 登记为上下文提案词，没有由此自动开启对应提案。

`precedence` 定义本地绑定力：comma=1、assignment=2、conditional=3、logical / nullish=4/5、binary=6～14、prefix=15、update=16、member / call=17。`is_right_associative` 标记 assignment、power 等右结合项；nullish 与逻辑操作符混用、指数左侧一元限制和 TS 的 as / satisfies 由 parser 检查。P0 的五个 AST Operator 在 P2 扩展完整 grammar / printer 时统一接入这些定义。

LexicalGoal 区分 Div、RegExp、TemplateTail、RegExpOrTemplateTail、JsxTag、JsxText 和 JsxAttribute，七种目标均可用。没有 pending token 时省略 goal 使用 Div；有 pending peek 时省略 goal 复用缓存目标，显式传不同 goal 则重读当前 token。Regexp / template continuation / JSX 模式由 parser 选择，lexer 不猜测表达式或嵌套 brace 上下文。

`Scanner(source, bulk=Simd)` 启用 native ASCII bulk 候选，默认 `bulk=Scalar` 保留独立标量路径。identifier、水平 whitespace、line / block comments、两种 JS quote、JSX name / text / quoted attribute 使用各自的安全字节分类；非 ASCII、escape、entity 与 delimiter 回到完整 scalar grammar / UTF-8 reader。数字、regexp 与 template 的纯 value readers 在本阶段保持原有路径。

Simd 在首次足够长的安全 run 才为当前 owning source view 建 private FixedArray，先标量读取至少 `max(512, source.length()/8)` 的安全前缀；完整 16-byte blocks 使用锁定 core/v128 intrinsics，末尾按同一 predicate 标量处理。input 适配实际复制一次，`simd_prepared_bytes()` 返回这个额外 payload 的 byte 数，未准备为 0；它不代表 RSS / headers / table memory。cache 只依赖不可变 source，rewind 后可复用，不改变词法结果或跨 generation 共享。

```mbt check
///|
test "native SIMD cache stays source-local across a lexical rewind" {
  let bytes = Bytes::from_array(FixedArray::make(2048, b'a')[:])
  let source = @source.SourceText(
    bytes,
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let scanner = @lexer.Scanner(source, bulk=Simd)
  let checkpoint = scanner.checkpoint()
  let token = scanner.next()
  assert_eq(token.span.end, 2048)
  assert_eq(scanner.simd_prepared_bytes(), 2048)
  scanner.rewind(checkpoint)
  assert_eq(scanner.next(), token)
  assert_eq(scanner.simd_prepared_bytes(), 2048)
}
```

P1-12 的完整 scanner 压力基准计入准备、UTF-8 consumed 校验、tables 与释放；默认启用策略和普通 JS / TS / JSX 输入的整体收益在 P1-13 校准。experimental intrinsic 的 native C / ABI 与 lane / tail 差分有独立证据，升级工具链或平台必须重验。

Scanner 的 trivia 支持完整 WhiteSpace / LineTerminator、BOM、view 开头的 hashbang、line / block comments。html_comments=true 启用 script 的 Annex B `<!--` / 行首 `-->`，它们保存为 Line comment 的原始 span；parser 的 Script / CommonJs 目标启用，Module 禁用。Collect / Skip 只控制保存注释，全部消耗的原字节仍进行 UTF-8 校验。

`peek()` 首次扫描并缓存下一个 Token 值，重复 peek 和之后的 `next()` 不重复收集 token、comment 或 diagnostic。`position()` 在 peek 时保持逻辑未消费位置，消费缓存后推进；scanned token / comment 表可包含 peek 的结果，EOF 只保存一次。

`token_capacity` / `comment_capacity` constructor hints 以元素数计，默认 0，负数按 0；仅在对应表开启时预留。`token_capacity()` / `comment_capacity()` / `diagnostic_capacity()` 观察当前实际容量，rewind 恢复逻辑长度并保留可复用容量。core/backend 升级可能改变增长策略，capacity不作为序列化 schema。普通 corpus 的 byte 长度不足以精确预测 token 数，所以默认不采用 bytes/8 预留。

```mbt check
///|
test "explicit native table hints preserve lexical results" {
  let source = @source.SourceText(
    b"/*c*/x=1;",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let scanner = @lexer.Scanner(
    source,
    tokens=true,
    token_capacity=16,
    comment_capacity=4,
  )
  assert_true(scanner.token_capacity() >= 16)
  assert_eq(scanner.next().kind, Identifier)
  assert_eq(scanner.comments().length(), 1)
  let disabled = @lexer.Scanner(
    source,
    tokens=false,
    comments=Skip,
    token_capacity=1000,
  )
  assert_eq(disabled.token_capacity(), 0)
}
```

P1-13 的普通 corpus / 独立内存结果支持默认 Scalar、显式容量与按需 Store，见 ADR-0003。改变 pending goal 时，内部 rescan 原地更新 peek_token 并返回 Bool；公开 regexp / template rescan 继续返回 Option[Token]。

`checkpoint()` 保存全部可回滚词法状态与 token / comment / diagnostic 的有效长度，不复制表。`rewind(checkpoint)` 一次性恢复并消费该 handle 与所有后续 handle，较早的外层 handle 仍有效；`commit(checkpoint)` 只接受最新 handle，保留当前扫描结果。Scanner 的 `max_checkpoints` 默认 128，非正数禁用；达到深度或唯一 nonce 上限返回 LimitExceeded。首次建立 checkpoint 才分配 active marker buffer，marker 不持有 scanner，handle 拥有 scanner / source。

错误以 checked CheckpointError 返回：来自其他 Scanner（即使使用同一 SourceText）为 ForeignScanner；已消费或失效为 Expired；非最新 handle 的 commit 为 NotLatest。失败不改变有效状态。caller 应在 speculative scan / mode change 前建立 checkpoint；rescan 会使其重写 raw frontier 之后的 handle 失效，较早的不可变 prefix 仍可恢复。

`preflight_checkpoint(handle, latest=...)` 只读验证 owner/nonce/frontiers/latest，不消费 handle；用于 parser/AST/scanner 组合事务时，所有 owner 必须预检成功才开始写入。`current_goal()` 返回最近扫描 token 或 pending peek 的 lexical goal，不推进、不分配。

Token 值、source bytes view、已发布的 cooked units 在回滚后仍有效。`tokens()` / `comments()` / `diagnostics()` 是当前可变表的只读视图；需要跨回滚或 rescan 保留完整表时先 `to_owned()`，不能把 live table view 当作 immutable snapshot。

```mbt check
///|
test "native speculative scanning rolls back once without copying token tables" {
  let source = @source.SourceText(
    b"/*prefix*/ /x/g",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let scanner = @lexer.Scanner(source, tokens=true)
  let checkpoint = scanner.checkpoint()
  assert_eq(scanner.peek(goal=RegExp).kind, RegExpLiteral)
  assert_eq(scanner.current_goal(), @lexer.LexicalGoal::RegExp)
  scanner.preflight_checkpoint(checkpoint, latest=true)
  scanner.rewind(checkpoint)
  assert_eq(scanner.position(), 0)
  assert_eq(scanner.comments().length(), 0)
  assert_eq(scanner.next().kind, Slash)
  let checkpoint = scanner.checkpoint()
  assert_eq(scanner.next().kind, Identifier)
  scanner.commit(checkpoint)
  assert_eq(scanner.tokens().length(), 2)
}
```

标点识别器从 schema 生成 lead-byte 分支，最长拼写优先，不逐 token 遍历整个词汇表。`?.` 后紧邻 DecimalDigit 时只消费 `?`，让 `.5` 等继续作为数字。`#` 的普通 scanner 入口按 private identifier 规则处理，Hash 保留在固定拼写登记 / 识别器中。

`rescan_regexp(token)` 只重读最新 Slash / SlashEquals，成功返回新的 token，过期 / 非 slash 参数返回 None 且不改变状态。它支持已消费与 pending-peek token；原 token / 其诊断替换，前置注释和 trivia 诊断保持。regexp raw body 检查字符类、escape、slash delimiter 与全部 line terminator；源 UTF-8 错误在 body 记录首个坏 byte，剩余 consumed bytes 仍校验。flags 消费完整 IdentifierPart run，支持 d / g / i / m / s / u / v / y，拒绝未知、重复、escape 和 u/v 同时出现。

`Token::regexp_parts(source)` 独立验证 raw，返回 owning pattern / flags byte views 和 stable mask；RegExpError offset 相对整个 token。mask 的 d / g / i / m / s / u / v / y 分别为 1 / 2 / 4 / 8 / 16 / 32 / 64 / 128，对应 REGEXP_* 常量。pattern 排除 delimiter 且不解码为 String；完整 pattern grammar 在 P2-06 检查。

```mbt check
///|
test "explicit regexp goal preserves raw parts and a pending peek" {
  let source = @source.SourceText(
    b"/* comment */ /[a/b]/gu",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let scanner = @lexer.Scanner(source, tokens=true)
  let slash = scanner.peek()
  let regexp = scanner.rescan_regexp(slash).unwrap()
  assert_eq(scanner.next(), regexp)
  let parts = regexp.regexp_parts(source)
  assert_eq(parts.pattern, b"[a/b]"[:])
  assert_eq(parts.flags, b"gu"[:])
  assert_eq(parts.mask, @lexer.REGEXP_GLOBAL | @lexer.REGEXP_UNICODE)
  assert_eq(scanner.comments().length(), 1)
  assert_eq(scanner.tokens().length(), 1)
}
```

数字扫描支持十进制、fraction / exponent、`0b` / `0o` / `0x`、separator 与 `n` suffix。原始 byte span 不转换为 String 或整数；合法 separator 保存 NUMERIC_SEPARATOR，Annex B 前导零保存 LEGACY_OCTAL / LEGACY_NON_OCTAL_DECIMAL，供 parser 的 strict 上下文检查。非法 separator、空 radix、指数 / BigInt 限制和紧邻标识符会得到 Unknown 与稳定 InvalidNumber；scanner 恢复到 delimiter。BigIntLiteral 已可扫描，完整 BigInt AST / grammar 在 P2 实施。

字符串扫描保留 raw span，检查 quote、hex / Unicode / legacy escape、continuation 和全部被消费的 UTF-8。无 escape 不建 cooked 文本；unescaped LF / CR 终止字符串，U+2028 / U+2029 按 ECMAScript JSON superset 允许出现在 raw 内容中。HAS_ESCAPE、BRACED_UNICODE_ESCAPE、LINE_CONTINUATION、LEGACY_OCTAL_ESCAPE / LEGACY_NON_OCTAL_ESCAPE 分别保留；Module parser 拒绝 legacy escape，完整 strict directive 在 P2 实施。

`Token::string_text(source)` 按需返回不可变 CookedText，`units()` 是 owning ArrayView[UInt16]，`length()` 计 UTF-16 units。它独立校验 raw spelling，不信任可伪造 flags；LiteralError 的 offset 相对整个 token（含 opening quote）。`\uD800` / `\u{D800}` 合法地产生单个 surrogate unit，UTF-8 source 中编码的 surrogate 则拒绝。普通 ASCII 直接写 UInt16，非 ASCII 使用严格 decoder，再按需拆成 surrogate pair；不用 Char/String 转换孤立 surrogate。

`CookedStore(source).string_text(token)` 按 source span / token role / value flavor 缓存成功结果，并用完整 UTF-16 内容比较去重（哈希冲突仍检查内容）。同一请求再次访问不重复解码；不同 span 的首次请求会产生临时值，重复内容随后复用已有值。token_count 计缓存的 token / role / flavor 槽位，value_count 计 unique unit buffers；template TV / TRV 各占一槽。Store 拥有固定 source generation，revision 使用独立 Store；retained CookedText / units view 在原 Store 释放后仍有效。扫描与 parser 不隐含填充这个缓存，也不做 NFC / NFKC。

```mbt check
///|
test "requested string values preserve lone UTF-16 surrogates" {
  let source = @source.SourceText(
    b"'\\uD800' '\\u{D800}'",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let scanner = @lexer.Scanner(source)
  let store = @lexer.CookedStore(source)
  assert_eq(store.value_count(), 0)
  let first = store.string_text(scanner.next())
  let second = store.string_text(scanner.next())
  assert_eq(first.units(), [0xd800])
  assert_eq(first, second)
  assert_eq(store.token_count(), 2)
  assert_eq(store.value_count(), 1)
}
```

Token 为内联 kind / flags / byte Span。NEWLINE_BEFORE、HAS_ESCAPE、INVALID_ESCAPE 以及数字、legacy escape、line continuation、JSX entity 标记使用 schema 中的独立位；`is_valid` 只检查已登记 flag 和源码范围，不代替 literal、grammar 或 strict 语义验证。错误消息仍由 diagnostics 按需生成。

`unicode_id_start/continue` 查询精确 UCD 属性，`identifier_start/continue` 增加 ECMAScript 的 `$`、`_`、U+200C / U+200D；不做 NFC / NFKC 归一化。参数是已解码 scalar，surrogate 或 >U+10FFFF 返回 false。ASCII 使用 128 B 表；非 ASCII 用 512-codepoint 分块和去重叶子查询。两套 Unicode 表与 ASCII 表有效 payload 合计 15,040 B，不包含 runtime header / RSS。

TemplateHead 从 opening backtick 到 `${`，Middle 从 substitution-closing `}` 到下一个 `${`，Tail 从 `}` 到 closing backtick；NoSubstitutionTemplate 同时包含两端 backtick。普通目标识别 opening template，continuation 由 TemplateTail / RegExpOrTemplateTail 或最新 RightBrace 的 rescan_template 显式选择。对象 / block brace 与嵌套层级由 parser 决定，不增加 lexer 猜测栈。

`template_source(source)` 保留 delimiter 之间的原始 bytes（含 CR / escapes）；`template_text(source)` 返回 TV 的 UTF-16 units，invalid escape 返回 None，表示 tagged template 的 undefined cooked 值；`template_raw_text(source)` 返回 TRV，保留 escape 拼写。TV 与 TRV 都将 source CR / CRLF 归一为 LF；escape `\r` / `\u000D` 产生的 TV code unit 仍是 CR。源码 UTF-8 / delimiter / role 错误继续返回 LiteralError，tagged 语义不能隐藏源编码错误。非法 template escape 仅保留 INVALID_ESCAPE，untagged 语法检查在 P2 接入。

CookedStore 的 template_text / template_raw_text 分别缓存 TV（含合法 None）与 TRV，按完整 unit 内容和字符串共用 value intern 表。三类请求使用 16 B 内联 key 的不同 flavor，不会将 raw / cooked 或错误 role 混用。

```mbt check
///|
test "tagged invalid escape retains raw value and undefined cooked value" {
  let source = @source.SourceText(
    b"`\\x`",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let scanner = @lexer.Scanner(source)
  let token = scanner.next()
  let store = @lexer.CookedStore(source)
  assert_true(store.template_text(token) is None)
  assert_eq(store.template_raw_text(token).units(), [92, 120])
  assert_eq(token.template_source(source), b"\\x"[:])
  assert_eq(scanner.diagnostics().length(), 0)
}
```

`ascii_flags` 返回 identifier start / continue、WhiteSpace、LineTerminator、decimal / hex 六种分类；非 ASCII byte 返回 0。`whitespace` 使用 UnicodeData 的 Zs 加 TAB / VT / FF / U+FEFF，`line_terminator` 为 LF / CR / U+2028 / U+2029。U+0085、U+180E、U+200B 不属于这两组。

JsxTag 保留 raw Unicode / hyphen 名称为 JsxIdentifier，keywords 同样是 JSX 名称；dot / colon 分开供 grammar 解析。`jsx_name(source)` 验证并返回 owning name bytes，不接受 escape / private name / 非法 UTF-8。Tag 内的 `< > / = { } . :` 各自消费，避免 closing `>` 与后续 text `=` 合并。Tag / Attribute 目标的 quote 使用 literal backslash / newline 规则，并保存 JSX_ATTRIBUTE（2048）；普通 string_text 拒绝该角色。

JsxText 不跳过 whitespace、BOM、comment-like 或 hashbang-like 内容，停在 `< { > }`。`<` / `{` 返回结构 token，裸 `>` / `}` 返回有界 Unknown 与 InvalidJsxText；所有 consumed UTF-8 仍校验。将普通 pending peek 切换到 JsxText 时，恢复并重新读取之前被跳过的 raw trivia，包括 EOF 只剩 whitespace / comments 的情况；相应旧表项 / 诊断不会重复。反向切换重新应用目标的 trivia 规则。

`jsx_text(source)` / `jsx_attribute_text(source)` 返回 entity-decoded UTF-16，保留 source whitespace / backslashes。支持固定 253 个 XHTML 名称（含 apos）与 decimal / lowercase-x hexadecimal references，均需 semicolon；unknown / malformed / >U+10FFFF 保留原文，不应用 HTML5 replacement table。numeric surrogate reference 可以形成 JS surrogate unit，raw surrogate UTF-8 仍拒绝。子节点 whitespace lowering 在 P5 实施，本 API 不做 trim / collapse。CookedStore 两种 JSX 方法分别使用独立 value flavor；同值仍与其他 literal 共用 intern 表。

```mbt check
///|
test "JSX attribute keeps backslashes and decodes XHTML entities" {
  let source = @source.SourceText(
    b"\"a\\n&amp;\"",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let scanner = @lexer.Scanner(source)
  let token = scanner.next(goal=JsxAttribute)
  let store = @lexer.CookedStore(source)
  assert_eq(store.jsx_attribute_text(token).units(), [97, 92, 110, 38])
  assert_true((token.flags & @lexer.JSX_ATTRIBUTE) != 0U)
  assert_eq(scanner.diagnostics().length(), 0)
}
```

XHTML facts 的维护输入为 schema/jsx.entities.tsv，原始 yuku source / input / license SHA256 在 third_party/jsx_entities/lock.json，MIT notice 原样保留。tools/generate_jsx_entities.mbtx --check 验证数据、许可与格式化生成结果；--report 可以保存新的 immutable 证据。

原始数据与许可在 third_party/unicode/17.0.0，SHA256 在 unicode.lock.json；schema/lexer.tokens.tsv 与 lexer.flags.tsv 是维护输入。`tools/generate_lexer.mbtx --check` 验证原始指纹与四个格式化生成文件逐字一致，默认报告在 _build/lexer-generation.json；`--report docs/evidence/<new-file>.json` 保存新的历史证据并拒绝覆盖。`tools/verify_lexer_registry.mbtx` 按独立区间 oracle 对所有 1,114,112 个位置做 native 差分，并核对全部拼写和运算符登记。
