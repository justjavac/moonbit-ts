///|
test "pending EOF replays script-only HTML and hashbang trivia back into JSX tag tokens" {
  for
    (bytes, kind) in [
      (b"<!--", @lexer.TokenKind::LessThan),
      (b"<!--x", LessThan),
      (b"#!x", Hash),
    ] {
    let scanner = @lexer.Scanner(input(bytes), html_comments=true, tokens=true)
    let before = scanner.checkpoint()
    let tag = scanner.peek(goal=JsxTag)
    assert_eq(tag.kind, kind)
    assert_eq(scanner.peek(goal=RegExp).kind, Eof)
    assert_eq(scanner.comments().length(), 1)
    assert_eq(scanner.peek(goal=JsxTag), tag)
    assert_eq(scanner.comments().length(), 0)
    assert_eq(scanner.tokens(), [tag])
    scanner.rewind(before)
    assert_eq(scanner.next(goal=JsxTag), tag)
  }
}

///|
fn jsx_units(bytes : BytesView) -> Array[UInt16] raise {
  let text = @utf8.decode(bytes, ignore_bom=false)
  Array::makei(text.length(), index => text[index])
}

///|
test "JSX tag names quoted attributes and text keep lexical boundaries and raw whitespace" {
  let scanner = @lexer.Scanner(
    input(
      b"<if.foo-bar ns:attr=\"a\\n&amp;\r\nb\"> =\n/*raw*/&lt;{x}</if.foo-bar>",
    ),
    tokens=true,
  )
  let prefix : Array[@lexer.TokenKind] = [
    LessThan,
    JsxIdentifier,
    Dot,
    JsxIdentifier,
    JsxIdentifier,
    Colon,
    JsxIdentifier,
    Equals,
  ]
  for kind in prefix {
    assert_eq(scanner.next(goal=JsxTag).kind, kind)
  }
  let attribute = scanner.next(goal=JsxTag)
  assert_eq(attribute.kind, StringLiteral)
  assert_true((attribute.flags & @lexer.JSX_ATTRIBUTE) != 0U)
  assert_true((attribute.flags & @lexer.HAS_ENTITY) != 0U)
  assert_false((attribute.flags & @lexer.HAS_ESCAPE) != 0U)
  assert_eq(attribute.jsx_attribute_text(scanner.source()).units(), [
    97, 92, 110, 38, 13, 10, 98,
  ])
  assert_eq(scanner.next(goal=JsxTag).kind, GreaterThan)
  let text = scanner.next(goal=JsxText)
  assert_eq(text.kind, JsxText)
  assert_false(text.newline_before())
  assert_eq(scanner.source().slice(text.span).unwrap(), b" =\n/*raw*/&lt;"[:])
  assert_eq(
    text.jsx_text(scanner.source()).units(),
    jsx_units(b" =\n/*raw*/<")[:],
  )
  assert_eq(scanner.comments().length(), 0)
  assert_eq(scanner.next(goal=JsxText).kind, LeftBrace)
  assert_eq(scanner.next().kind, Identifier)
  assert_eq(scanner.next().kind, RightBrace)
  assert_eq(scanner.next(goal=JsxText).kind, LessThan)
  let suffix : Array[@lexer.TokenKind] = [
    Slash,
    JsxIdentifier,
    Dot,
    JsxIdentifier,
    GreaterThan,
  ]
  for kind in suffix {
    assert_eq(scanner.next(goal=JsxTag).kind, kind)
  }
  assert_eq(scanner.next(goal=JsxText).kind, Eof)
  assert_eq(scanner.diagnostics().length(), 0)
}

///|
test "JSX text goal replays skipped raw trivia including an EOF over whitespace or comments" {
  for
    raw in [
      b" \n/* comment */tail", b"\xef\xbb\xbf// raw\nend", b"\n ", b"// only", b"/* unterminated",
    ] {
    let scanner = @lexer.Scanner(input(raw), tokens=true)
    ignore(scanner.peek())
    let text = scanner.peek(goal=JsxText)
    assert_eq(text.kind, JsxText)
    assert_eq(text.span.start, 0)
    assert_eq(text.span.end, raw.length())
    assert_eq(scanner.position(), 0)
    assert_eq(scanner.comments().length(), 0)
    assert_eq(scanner.diagnostics().length(), 0)
    assert_eq(text.jsx_text(scanner.source()).units(), jsx_units(raw)[:])
    assert_eq(scanner.next(), text)
    let eof = scanner.next(goal=JsxText)
    assert_eq(eof.kind, Eof)
    assert_eq(scanner.next(), eof)
    assert_eq(scanner.tokens().length(), 2)
  }
  let scanner = @lexer.Scanner(input(b" /*\xff*/\nname"), tokens=true)
  assert_eq(scanner.peek(goal=JsxText).kind, Unknown)
  assert_eq(scanner.diagnostics().length(), 1)
  assert_eq(scanner.peek(goal=Div).kind, Identifier)
  assert_eq(scanner.comments().length(), 1)
  assert_eq(scanner.diagnostics().length(), 1)
  assert_eq(scanner.diagnostics()[0].code, InvalidUtf8)
  assert_eq(scanner.peek(goal=RegExp).kind, Identifier)
  assert_eq(scanner.diagnostics().length(), 1)
  let html = @lexer.Scanner(input(b" --> comment\nname"), html_comments=true)
  assert_eq(html.peek(goal=JsxText).kind, JsxText)
  assert_eq(html.peek(goal=Div).kind, Identifier)
  assert_eq(html.comments().length(), 1)
}

///|
test "JSX identifiers allow raw Unicode and hyphens while escapes and malformed source fail" {
  for
    raw in [
      b"if", b"data-value", b"\xe4\xb8\xad-\xf0\x90\x90\x80", b"$x", b"_x2",
    ] {
    let scanner = @lexer.Scanner(input(raw))
    let token = scanner.next(goal=JsxTag)
    assert_eq(token.kind, JsxIdentifier)
    assert_eq(token.jsx_name(scanner.source()), raw[:])
    assert_eq(scanner.next(goal=JsxTag).kind, Eof)
    assert_eq(scanner.diagnostics().length(), 0)
  }
  let scanner = @lexer.Scanner(input(b"\\u0061"))
  assert_eq(scanner.next(goal=JsxTag).kind, Unknown)
  assert_eq(scanner.diagnostics()[0].code, InvalidIdentifierEscape)
  assert_eq(scanner.next(goal=JsxTag).kind, JsxIdentifier)
  for raw in [b"\xffname", b"\"\xff\"", b"\"\xed\xa0\x80\""] {
    let scanner = @lexer.Scanner(input(raw))
    assert_eq(scanner.next(goal=JsxTag).kind, Unknown)
    assert_true(scanner.diagnostics().any(d => d.code == InvalidUtf8))
  }
  let text = @lexer.Scanner(input(b">}"))
  assert_eq(text.next(goal=JsxText).kind, Unknown)
  assert_eq(text.next(goal=JsxText).kind, Unknown)
  assert_eq(text.diagnostics().length(), 2)
  assert_eq(text.diagnostics()[0].code, InvalidJsxText)
  let quote = @lexer.Scanner(input(b"\"a\nb"))
  assert_eq(quote.next(goal=JsxAttribute).kind, Unknown)
  assert_eq(quote.diagnostics()[0].code, UnterminatedString)
}

///|
async test "all locked XHTML entity names decode without implicit HTML5 normalization" {
  let text = @fs.read_file("schema/jsx.entities.tsv").text()
  let mut checked = 0
  for line in text.split("\n") {
    let line = line.trim().to_owned()
    if line == "" || line.has_prefix("#") {
      continue
    }
    let cells = line.split("\t").to_array()
    let raw = @utf8.encode("&\{cells[0]};")
    let code = @string.parse_int(cells[1], radix=0)
    let scanner = @lexer.Scanner(input(raw))
    let token = scanner.next(goal=JsxText)
    assert_eq(token.kind, JsxText)
    assert_true((token.flags & @lexer.HAS_ENTITY) != 0U)
    let value = token.jsx_text(scanner.source())
    assert_eq(value.units(), [code.reinterpret_as_uint().to_uint16()])
    assert_eq(scanner.diagnostics().length(), 0)
    checked += 1
  }
  assert_eq(checked, @lexer.JSX_ENTITY_COUNT)
  assert_eq(checked, 253)
}

///|
test "numeric JSX references retain astral lone surrogate and malformed literal semantics" {
  let cases : Array[(Bytes, Array[UInt16])] = [
    (b"&#0;", [0]),
    (b"&#65;", [65]),
    (b"&#x41;", [65]),
    (b"&#128512;", [0xd83d, 0xde00]),
    (b"&#x1f600;", [0xd83d, 0xde00]),
    (b"&#xD800;", [0xd800]),
    (b"&#55296;", [0xd800]),
    (b"&#x10FFFF;", [0xdbff, 0xdfff]),
  ]
  for (raw, units) in cases {
    let scanner = @lexer.Scanner(input(raw))
    let token = scanner.next(goal=JsxText)
    assert_true((token.flags & @lexer.HAS_ENTITY) != 0U)
    assert_eq(token.jsx_text(scanner.source()).units(), units[:])
  }
  for
    raw in [
      b"&NoSuch;", b"&AMP;", b"&amp", b"&;", b"&#;", b"&#x;", b"&#X41;", b"&#x110000;",
      b"&#999999999999999999999999999;",
    ] {
    let scanner = @lexer.Scanner(input(raw))
    let token = scanner.next(goal=JsxText)
    assert_eq(token.jsx_text(scanner.source()).units(), jsx_units(raw)[:])
    assert_eq(token.flags & @lexer.HAS_ENTITY, 0U)
    assert_eq(scanner.diagnostics().length(), 0)
  }
}

///|
test "JSX and JavaScript value flavors never share an incompatible cached decode" {
  let scanner = @lexer.Scanner(input(b"\"a\\n&amp;\""))
  let token = scanner.next(goal=JsxAttribute)
  let store = @lexer.CookedStore(scanner.source())
  let attr = store.jsx_attribute_text(token)
  assert_eq(attr.units(), [97, 92, 110, 38])
  assert_eq(store.jsx_attribute_text(token), attr)
  assert_eq(store.token_count(), 1)
  try store.string_text(token) catch {
    @lexer.LiteralError::InvalidToken => ()
    _ => fail("wrong ordinary string rejection")
  } noraise {
    _ => fail("JSX attribute used JavaScript escape rules")
  }
  let as_string = { ..token, flags: 0U, }
  assert_eq(store.string_text(as_string).units(), [97, 10, 38, 97, 109, 112, 59])
  assert_eq(store.token_count(), 2)
  assert_eq(store.value_count(), 2)
  for
    (raw, attribute) in [
      (b"bad<text", false),
      (b"bad}text", false),
      (b"\xff", false),
      (b"\"a\"b\"", true),
      (b"\"\xff\"", true),
    ] {
    let source = input(raw)
    let token : @lexer.Token = {
      kind: if attribute {
        StringLiteral
      } else {
        JsxText
      },
      flags: if attribute {
        @lexer.JSX_ATTRIBUTE
      } else {
        0U
      },
      span: { start: 0, end: raw.length(), },
    }
    let store = @lexer.CookedStore(source)
    try {
      if attribute {
        ignore(store.jsx_attribute_text(token))
      } else {
        ignore(store.jsx_text(token))
      }
    } catch {
      _ => ()
    } noraise {
      _ => fail("forged JSX spelling was accepted")
    }
    assert_eq(store.token_count(), 0)
  }
  let retained = {
    let scanner = @lexer.Scanner(input(b"&#xD800;"))
    let store = @lexer.CookedStore(scanner.source())
    store.jsx_text(scanner.next(goal=JsxText)).units()
  }
  assert_eq(retained, [0xd800])
}
