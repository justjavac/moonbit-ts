///|
/// Deterministic 32-bit LCG state; fixed unsigned arithmetic defines the stream.
priv struct Random {
  mut state : UInt32
}

///|
fn Random::choose(self : Random, bound : Int32) -> Int32 {
  self.state = self.state * 1664525U + 1013904223U
  (self.state % bound.reinterpret_as_uint()).reinterpret_as_int()
}

///|
/// Compose independently specified closed lexical productions and trivia.
pub fn generated_fixture(
  seed : UInt32,
  index : Int32,
  chunks~ : Int32 = 8,
) -> Fixture {
  let random : Random = {
    state: seed ^ (index.reinterpret_as_uint() * 0x9e3779b9U),
  }
  let pool = fixed_fixtures().filter(f => {
    f.layer != "lexical-invalid" &&
    !f.html_comments &&
    f.expected.length() > 1 &&
    f.expected[0].goal != JsxText &&
    f.expected[f.expected.length() - 2].goal != JsxText
  })
  let buffer = @buffer.Buffer()
  let tokens : Array[Expected] = []
  let comments : Array[@lexer.Comment] = []
  let mut length = 0
  for chunk in 0..<chunks {
    if chunk > 0 {
      buffer.write_bytesview(b"\n")
      length += 1
    }
    let prefix = random.choose(6)
    let (bytes, flags) : (Bytes, UInt32) = match prefix {
      0 => (b" ", 0U)
      1 => (b"\r\n", 1U)
      2 => (b" //fuzz\n", 1U)
      3 => (b" /*fuzz*/ ", 0U)
      4 => (b"\xe2\x80\xa8", 1U)
      _ => (b"\xef\xbb\xbf", 0U)
    }
    if prefix == 2 {
      comments.push({
        kind: Line,
        span: { start: length + 1, end: length + 7, },
      })
    } else if prefix == 3 {
      comments.push({
        kind: Block,
        span: { start: length + 1, end: length + 9, },
      })
    }
    buffer.write_bytesview(bytes)
    length += bytes.length()
    let part = pool[random.choose(pool.length())]
    for i, item in part.expected[:part.expected.length() - 1] {
      tokens.push({
        token: {
          kind: item.token.kind,
          flags: item.token.flags |
          (if i == 0 { flags | (if chunk > 0 { 1U } else { 0U }) } else { 0U }),
          span: {
            start: length + item.token.span.start,
            end: length + item.token.span.end,
          },
        },
        goal: item.goal,
        value: item.value,
      })
    }
    for comment in part.comments {
      comments.push({
        kind: comment.kind,
        span: {
          start: length + comment.span.start,
          end: length + comment.span.end,
        },
      })
    }
    buffer.write_bytesview(part.bytes)
    length += part.bytes.length()
  }
  buffer.write_bytesview(b"\n")
  fixture(
    "generated-\{seed}-\{index}",
    buffer.to_bytes(),
    tokens,
    comments~,
    eof_flags=1U,
    html_comments=false,
    reference="independent fixed productions + deterministic trivia composition",
  )
}

///|
/// Mutate fixed seeds or generate raw bytes without assuming UTF-8 or grammar.
pub fn mutated_bytes(seed : UInt32, index : Int32) -> Bytes {
  let random : Random = {
    state: seed ^ (index.reinterpret_as_uint() * 0x85ebca6bU),
  }
  let pool = fixed_fixtures()
  let original = pool[random.choose(pool.length())].bytes
  let buffer = @buffer.Buffer()
  let operation = random.choose(6)
  let position = random.choose(original.length() + 1)
  match operation {
    0 => {
      buffer.write_bytesview(original[:position])
      if position < original.length() {
        buffer.write_bytesview(original[position + 1:])
      }
    }
    1 => {
      buffer.write_bytesview(original[:position])
      buffer.write_byte(random.choose(256).to_byte())
      buffer.write_bytesview(original[position:])
    }
    2 => {
      buffer.write_bytesview(original[:position])
      if position < original.length() {
        buffer.write_byte(
          (original[position].to_int() ^ (1 << random.choose(8))).to_byte(),
        )
        buffer.write_bytesview(original[position + 1:])
      }
    }
    3 => buffer.write_bytesview(original[:position])
    4 => {
      let specials = b"/\\`'\"<>\r\n\x00\xff{}$&;"
      buffer.write_bytesview(original[:position])
      for _ in 0..<random.choose(65) {
        buffer.write_byte(specials[random.choose(specials.length())])
      }
      buffer.write_bytesview(original[position:])
    }
    _ =>
      for _ in 0..<random.choose(129) {
        buffer.write_byte(random.choose(256).to_byte())
      }
  }
  let mutated = buffer.to_bytes()
  if index % 16 != 0 {
    return mutated
  }
  let extended = @buffer.Buffer()
  extended.write_bytesview(
    Bytes::from_array(FixedArray::make(1024 + random.choose(32) * 16, b'a')[:]),
  )
  extended.write_bytesview(mutated)
  extended.to_bytes()
}
