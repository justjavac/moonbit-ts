///|
/// Independently specified requested-value oracle for native lexical fixtures.
pub(all) enum Value {
  Name(Bytes)
  StringUnits(Array[UInt16])
  RegExp(Bytes, Bytes, UInt32)
  Template(Array[UInt16]?, Array[UInt16])
  JsxName(Bytes)
  JsxText(Array[UInt16])
  JsxAttribute(Array[UInt16])
}

///|
/// One explicit parser-supplied lexical goal and expected token/value.
pub(all) struct Expected {
  token : @lexer.Token
  goal : @lexer.LexicalGoal
  value : Value?
}

///|
/// Fixed source and expected lexical results, classified independently of grammar.
pub(all) struct Fixture {
  id : String
  layer : String
  reference : String
  bytes : Bytes
  expected : Array[Expected]
  comments : Array[@lexer.Comment]
  diagnostics : Array[(UInt32, @source.Span)]
  html_comments : Bool
}

///|
/// Construct the expected span from a literal spelling, without calling a lexer.
fn expected(
  kind : @lexer.TokenKind,
  text : BytesView,
  start : Int32,
  flags~ : UInt32 = 0U,
  goal~ : @lexer.LexicalGoal = Div,
  value? : Value,
) -> Expected {
  {
    token: { kind, flags, span: { start, end: start + text.length(), }, },
    goal,
    value,
  }
}

///|
/// Append a specified EOF to an independently defined token trace.
fn fixture(
  id : String,
  bytes : Bytes,
  tokens : Array[Expected],
  layer~ : String = "lexical-valid",
  reference~ : String = "ECMA-262 2025 lexical grammar",
  comments~ : Array[@lexer.Comment] = [],
  diagnostics~ : Array[(UInt32, @source.Span)] = [],
  eof_flags~ : UInt32 = 0U,
  html_comments~ : Bool = false,
) -> Fixture {
  tokens.push(expected(Eof, b"", bytes.length(), flags=eof_flags))
  {
    id,
    layer,
    reference,
    bytes,
    expected: tokens,
    comments,
    diagnostics,
    html_comments,
  }
}

///|
/// Readable failure detail with no dependence on diagnostic message formatting.
#derive(ToJson)
pub(all) struct Failure {
  check : String
  detail : String
}

///|
/// Describe structural results using stable IDs and byte spans.
fn token_json(token : @lexer.Token) -> Json {
  {
    "kind": token.kind.id(),
    "flags": token.flags,
    "start": token.span.start,
    "end": token.span.end,
  }
}

///|
/// Verify requested owning values against independently specified bytes/units.
fn check_value(
  source : @source.SourceText,
  token : @lexer.Token,
  value : Value,
) -> Bool {
  try {
    match value {
      Name(bytes) => token.identifier_text(source) == bytes[:]
      StringUnits(units) => token.string_text(source).units() == units[:]
      RegExp(pattern, flags, mask) => {
        let parts = token.regexp_parts(source)
        parts.pattern == pattern[:] &&
        parts.flags == flags[:] &&
        parts.mask == mask
      }
      Template(cooked, raw) => {
        let text = token.template_text(source)
        let valid = match (text, cooked) {
          (None, None) => true
          (Some(text), Some(units)) => text.units() == units[:]
          _ => false
        }
        valid && token.template_raw_text(source).units() == raw[:]
      }
      JsxName(bytes) => token.jsx_name(source) == bytes[:]
      JsxText(units) => token.jsx_text(source).units() == units[:]
      JsxAttribute(units) =>
        token.jsx_attribute_text(source).units() == units[:]
    }
  } catch {
    _ => false
  }
}

///|
/// Compare one complete trace including flags, tables, EOF and requested values.
pub fn verify_fixture(
  fixture : Fixture,
  peek~ : Bool = false,
  bulk~ : @lexer.BulkPolicy = Scalar,
) -> Failure? {
  let source = @source.SourceText(
    fixture.bytes,
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let scanner = @lexer.Scanner(
    source,
    tokens=true,
    html_comments=fixture.html_comments,
    bulk~,
  )
  for index, item in fixture.expected {
    let actual = if peek {
      let position = scanner.position()
      let token = scanner.peek(goal=item.goal)
      if scanner.position() != position || scanner.peek() != token {
        return Some({
          check: "peek",
          detail: "\{fixture.id} at token \{index}",
        })
      }
      if scanner.next() != token {
        return Some({
          check: "peek-consume",
          detail: "\{fixture.id} at token \{index}",
        })
      }
      token
    } else {
      scanner.next(goal=item.goal)
    }
    if actual != item.token {
      return Some({
        check: "token",
        detail: "\{fixture.id} at \{index}: expected \{token_json(item.token).stringify()}, actual \{token_json(actual).stringify()}",
      })
    }
    if item.value is Some(value) && !check_value(source, actual, value) {
      return Some({ check: "value", detail: "\{fixture.id} at token \{index}", })
    }
  }
  if scanner.comments() != fixture.comments[:] {
    return Some({ check: "comments", detail: fixture.id, })
  }
  if scanner.diagnostics().map(d => (d.code.id(), d.span)) !=
    fixture.diagnostics {
    return Some({
      check: "diagnostics",
      detail: "\{fixture.id}: \{Repr(scanner.diagnostics().map(d => (d.code.id(), d.span)))}",
    })
  }
  if scanner.tokens() != fixture.expected.map(item => item.token)[:] {
    return Some({ check: "token-table", detail: fixture.id, })
  }
  let eof = scanner.next()
  if eof.kind != Eof || scanner.tokens().length() != fixture.expected.length() {
    return Some({ check: "eof", detail: fixture.id, })
  }
  None
}
