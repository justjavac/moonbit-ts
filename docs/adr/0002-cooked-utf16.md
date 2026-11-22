# ADR-0002：按需 UTF-16 cooked 文本与源码内缓存

状态：Accepted。日期：2026-11-21。执行与自检：Codex，按已授权的纯 native 目标；P1-06 源码、native 测试与 C ABI 已核对。

## 背景

JavaScript 字符串值由 UTF-16 code units 定义。`\uD800` 与 `\u{D800}` 都可以产生孤立 surrogate，源文件中的 UTF-8 surrogate 编码仍然非法。原始 byte span 要用于 printer / diagnostics，默认词法扫描不能为每个字符串建立额外文本。P0 的 source ownership 与 [ADR-0001](0001-native-ast-layout.md) 的紧凑 AST 已固定。

## 决定

CookedText 使用封装 Array[UInt16] 的单字段 tuple newtype；只提供 owning read-only units view。实际 release C 消除了 CookedText wrapper 对象，unit buffer 是连续 uint16_t，每 unit 2 B。发布后数组不再修改，hash / equality 比较完整 code-unit 内容。

scanner.string 只检查 raw / escape / UTF-8 并记录 flags，不调用 cooked decoder。Token::string_text(source) 在请求时独立验证 raw spelling并解码；不信任公开 token 的 flags。ASCII 直接写 UInt16，Unicode scalar 用共享 decoder，再拆成必要的 surrogate pair；escape 可以直接写孤立 surrogate。原型 AST / printer 继续保存 raw，不隐含填充 cooked 表。

CookedStore 拥有一个不可变 SourceText。span 缓存命中时直接返回已解码值；未命中先解码，再用 UTF-16 内容 intern，失败不入表。不同 spelling 可以共享同一 cooked 值，哈希冲突仍检查内容。source.revise 使用独立 Store，长期缓存随所属文件快照管理，retained units view 自己持有 buffer。

## 候选与后果

| 候选 | 收益 | 代价 / 决定 |
| --- | --- | --- |
| 通过普通 Unicode Char / String API 构造 | 易与现有文本 API 组合 | 已查 String::from_array 接受 Char；不能借此保证孤立 surrogate，未采用该路径 |
| WTF-8 byte pool | 与 UTF-8 raw 结构接近 | 需要全套 surrogate 编码与 JS UTF-16 操作契约，当前不增加这层表示 |
| 显式 UInt16 units + source-local cache | 语义直接，native unit 数据紧凑，scanner 保持 raw | 首次请求需要解码数组；不同 span 去重前仍有临时值与哈希费用；缓存需要快照生命周期管理 |

decoded array 初始容量上限 64 units，随后几何增长；不按 raw escape 的长拼写一次预留巨大 unit buffer。持久容量和数组头仍有成本，P1-13 将测量按需 decode / cache / unique-value 分布。若共享 arena 的实测收益足以抵消维护成本，再用新 ADR 变更存储；保持不可变值和 owning view 契约。

## 实际证据

7 个 release string tests 检查全部 65,536 fixed Unicode escapes、512 astral raw / braced 样本、512 个三位 octal spelling、raw / continuation / UTF-8、surrogate、去重、修改 copy / retained view、revision 与伪造 token。独立 parser / root / printer 用例通过。

MSVC ABI 断言通过：ScannedString 8 B、LiteralEscape 24 B、UInt16 array payload 16 B、unit 2 B、ArrayView[UInt16] 16 B。escape reader 与 raw string scanner 不直接调用 moonbit_malloc；按需 decode 及 intern 仍有实际分配。详见 [P1-06](../evidence/P1-06.md) 和 [C 证据](../evidence/p1-06-c-audit.json)。
