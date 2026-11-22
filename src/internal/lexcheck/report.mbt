///|
/// Canonical ASCII hex for exact arbitrary-byte reproducers.
pub fn hex(bytes : BytesView) -> String {
  let alphabet = [
    '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f',
  ]
  let text = StringBuilder()
  for byte in bytes {
    text.write_char(alphabet[byte.to_int() >> 4])
    text.write_char(alphabet[byte.to_int() & 15])
  }
  text.to_string()
}

///|
/// Decode only complete ASCII hexadecimal pairs, preserving invalid source bytes.
pub fn unhex(text : String) -> Bytes? {
  if text.length() % 2 != 0 {
    return None
  }
  let buffer = @buffer.Buffer()
  let mut high = -1
  for char in text {
    let digit = match char {
      '0'..<='9' => char.to_int() - 48
      'a'..<='f' => char.to_int() - 87
      'A'..<='F' => char.to_int() - 55
      _ => return None
    }
    if high < 0 {
      high = digit
    } else {
      buffer.write_byte((high * 16 + digit).to_byte())
      high = -1
    }
  }
  Some(buffer.to_bytes())
}

///|
/// Explicit goal names keep saved traces independent of enum representation.
fn goal_name(goal : @lexer.LexicalGoal) -> String {
  match goal {
    Div => "Div"
    RegExp => "RegExp"
    TemplateTail => "TemplateTail"
    RegExpOrTemplateTail => "RegExpOrTemplateTail"
    JsxTag => "JsxTag"
    JsxText => "JsxText"
    JsxAttribute => "JsxAttribute"
  }
}

///|
fn value_json(value : Value) -> Json {
  match value {
    Name(bytes) => { "role": "identifier", "utf8_hex": hex(bytes) }
    StringUnits(units) => { "role": "string", "units": units }
    RegExp(pattern, flags, mask) =>
      {
        "role": "regexp",
        "pattern_hex": hex(pattern),
        "flags_hex": hex(flags),
        "mask": mask,
      }
    Template(cooked, raw) => {
      let cooked : Json = match cooked {
        None => @json.null
        Some(units) => @json.to_json(units)
      }
      { "role": "template", "tv": cooked, "trv": raw }
    }
    JsxName(bytes) => { "role": "jsx-name", "utf8_hex": hex(bytes) }
    JsxText(units) => { "role": "jsx-text", "units": units }
    JsxAttribute(units) => { "role": "jsx-attribute", "units": units }
  }
}

///|
/// Export independent oracle data as an auditable, replayable native trace.
pub fn fixture_json(fixture : Fixture) -> Json {
  let tokens : Array[Json] = fixture.expected.map(item => {
    let value : Json = match item.value {
      None => @json.null
      Some(value) => value_json(value)
    }
    let token : Json = {
      "kind": item.token.kind.id(),
      "flags": item.token.flags,
      "start": item.token.span.start,
      "end": item.token.span.end,
      "goal": goal_name(item.goal),
      "value": value,
    }
    token
  })
  let comments : Array[Json] = fixture.comments.map(comment => {
    let kind = match comment.kind {
      Line => "Line"
      Block => "Block"
      Hashbang => "Hashbang"
    }
    let value : Json = {
      "kind": kind,
      "start": comment.span.start,
      "end": comment.span.end,
    }
    value
  })
  let diagnostics : Array[Json] = fixture.diagnostics.map(pair => {
    let value : Json = {
      "code": pair.0,
      "start": pair.1.start,
      "end": pair.1.end,
    }
    value
  })
  {
    "id": fixture.id,
    "layer": fixture.layer,
    "reference": fixture.reference,
    "source_hex": hex(fixture.bytes),
    "html_comments": fixture.html_comments,
    "tokens": tokens,
    "comments": comments,
    "diagnostics": diagnostics,
  }
}
