# 原生词法分析器

`Scanner` 从 UTF-8 `SourceText` 读取 token。调用方控制 lexical goal、可选 token 与注释表。检查点支持回退，诊断位置采用原始字节坐标。[源码目标](../../docs/SOURCE_GOALS.md) · [JSX 与 TSX](../../docs/JSX.md)

## 可运行示例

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
