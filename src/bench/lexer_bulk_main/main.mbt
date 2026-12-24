///|
/// Construct a declared lexical region; input creation is outside the timer.
fn fixture(
  name : String,
  length : Int32,
) -> (@source.SourceText, @lexer.LexicalGoal) {
  let buffer = @buffer.Buffer()
  let (prefix, byte, suffix, goal) : (Bytes, Byte, Bytes, @lexer.LexicalGoal) = match
    name {
    "identifier" => (b"x", b'a', b";", Div)
    "whitespace" => (b"", b' ', b"x", Div)
    "single-string" => (b"'", b'a', b"'", Div)
    "double-string" => (b"\"", b'a', b"\"", Div)
    "line-comment" => (b"//", b'a', b"\nx", Div)
    "block-comment" => (b"/*", b'a', b"*/x", Div)
    "jsx-name" => (b"x", b'a', b">", JsxTag)
    "jsx-text" => (b"", b'a', b"<", JsxText)
    "jsx-single-attribute" => (b"'", b'a', b"'", JsxAttribute)
    "jsx-double-attribute" => (b"\"", b'a', b"\"", JsxAttribute)
    _ => abort("unknown lexer bulk workload")
  }
  buffer.write_bytesview(prefix)
  buffer.write_bytesview(Bytes::from_array(FixedArray::make(length, byte)[:]))
  buffer.write_bytesview(suffix)
  (
    @source.SourceText(
      buffer.to_bytes(),
      file_id=@source.FileId::from_index(0).unwrap(),
    ),
    goal,
  )
}

///|
/// Consume the complete source, with real token/comment tables and UTF-8 checks.
fn scan(
  source : @source.SourceText,
  goal : @lexer.LexicalGoal,
  bulk : @lexer.BulkPolicy,
) -> @lexer.Scanner {
  let scanner = @lexer.Scanner(source, tokens=true, comments=Collect, bulk~)
  for ;; {
    if scanner.next(goal~).kind == Eof {
      break
    }
  }
  scanner
}

///|
/// Observe every produced token, comment and structural diagnostic.
fn checksum(scanner : @lexer.Scanner) -> UInt64 {
  let mut sum = 0UL
  for token in scanner.tokens() {
    sum = sum * 16777619UL +
      token.kind.id().to_uint64() +
      token.flags.to_uint64() +
      token.span.start.to_uint64() * 17UL +
      token.span.end.to_uint64() * 31UL
  }
  for comment in scanner.comments() {
    sum = sum * 16777619UL +
      comment.span.start.to_uint64() * 17UL +
      comment.span.end.to_uint64()
  }
  for diagnostic in scanner.diagnostics() {
    sum = sum * 16777619UL +
      diagnostic.code.id().to_uint64() +
      diagnostic.span.start.to_uint64() * 17UL +
      diagnostic.span.end.to_uint64()
  }
  sum
}

///|
/// Include construction, complete scan, result hashing and release for eight fresh scanners.
fn batch(
  source : @source.SourceText,
  goal : @lexer.LexicalGoal,
  bulk : @lexer.BulkPolicy,
) -> UInt64 {
  let mut sum = 0UL
  for _ in 0..<8 {
    sum += checksum(scan(source, goal, bulk))
  }
  sum
}

///|
fn main raise {
  guard @env.args()[1:] is [name, length, round] else {
    abort("lexer_bulk_main <workload> <run-bytes> <round>")
  }
  let length = @string.parse_int(length)
  let round = @string.parse_int(round)
  if length < 0 || length > 1_000_000 || round < 0 || round > 1 {
    abort("invalid bulk benchmark arguments")
  }
  let (source, goal) = fixture(name, length)
  let scalar = scan(source, goal, Scalar)
  let simd = scan(source, goal, Simd)
  let expected = checksum(scalar)
  assert_eq(checksum(simd), expected)
  assert_eq(simd.tokens(), scalar.tokens())
  assert_eq(simd.comments(), scalar.comments())
  assert_eq(simd.diagnostics().length(), 0)
  let measurements : Array[@support.Measurement] = []
  let policies : Array[@lexer.BulkPolicy] = if round == 0 {
    [Scalar, Simd]
  } else {
    [Simd, Scalar]
  }
  for bulk in policies {
    let name = if bulk == Scalar {
      "scalar-complete-batch8-release"
    } else {
      "simd-complete-batch8-release"
    }
    let measurement = @support.measure(name, () => batch(source, goal, bulk), value => {
      return value
    }).unwrap()
    assert_eq(measurement.checksum, expected * 8UL)
    measurements.push(measurement)
  }
  let mut hash = 14695981039346656037UL
  for byte in source.bytes() {
    hash = (hash ^ byte.to_uint64()) * 1099511628211UL
  }
  let report : Json = {
    "schema_version": 1,
    "backend": "native",
    "workload": name,
    "round": round,
    "run_bytes": length,
    "source_bytes": source.length(),
    "input_fnv1a64": hash.to_string(),
    "batch": 8,
    "token_count": scalar.tokens().length(),
    "comment_count": scalar.comments().length(),
    "diagnostic_count": scalar.diagnostics().length(),
    "simd_prepared_bytes_per_scan": simd.simd_prepared_bytes(),
    "measurements": @json.to_json(measurements),
    "boundary": "eight fresh complete native scanners per sample; token/comment tables, consumed UTF-8 validation, preparation, result hashing and release included; source construction and process startup excluded",
  }
  println(report.stringify())
}
