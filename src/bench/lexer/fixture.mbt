///|
/// Locked lexer-only source and explicit goals; no grammar work is deferred into timing.
pub(all) struct Fixture {
  id : String
  path : String
  sha256 : String
  source : @source.SourceText
  goals : Array[@native.LexicalGoal]
  tokens : Array[@native.Token]
  comments : Array[@native.Comment]
  token_checksum : UInt64
  full_checksum : UInt64
}

///|
fn goal(name : String) -> @native.LexicalGoal {
  match name {
    "Div" => Div
    "RegExp" => RegExp
    "TemplateTail" => TemplateTail
    "RegExpOrTemplateTail" => RegExpOrTemplateTail
    "JsxTag" => JsxTag
    "JsxText" => JsxText
    "JsxAttribute" => JsxAttribute
    _ => abort("unknown locked lexical goal")
  }
}

///|
fn token_hash(sum : UInt64, token : @native.Token) -> UInt64 {
  sum * 16777619UL +
  token.kind.id().to_uint64() +
  token.flags.to_uint64() +
  token.span.start.to_uint64() * 17UL +
  token.span.end.to_uint64() * 31UL
}

///|
fn comment_hash(sum : UInt64, comment : @native.Comment) -> UInt64 {
  sum * 16777619UL +
  comment.span.start.to_uint64() * 17UL +
  comment.span.end.to_uint64()
}

///|
/// Load a locked source, materialize its supplied goal sequence and validate all offsets.
pub async fn Fixture::load(id : String) -> Fixture {
  if id == "combined-literals" {
    let fixture = Fixture::load("mixed-literals")
    return {
      ..fixture,
      id,
      goals: fixture.goals.map(goal => {
        if goal == RegExp || goal == TemplateTail {
          @native.LexicalGoal::RegExpOrTemplateTail
        } else {
          goal
        }
      }),
    }
  }
  guard @json.parse(@fs.read_file("bench/fixtures/lexer/manifest.json").text())
    is { "sources": Array(entries), .. } else {
    abort("invalid lexer corpus manifest")
  }
  let mut selected : Json? = None
  for entry in entries {
    if entry is { "id": String(name), .. } && name == id {
      selected = Some(entry)
    }
  }
  guard selected
    is Some(
      {
        "path": String(path),
        "sha256": String(sha256),
        "bytes": Number(length, ..),
        "overrides": Array(rules),
        ..
      },
    ) else {
    abort("locked workload missing")
  }
  let bytes = @fs.read_file(path).binary()
  assert_eq(bytes.length().to_double(), length)
  let source = @source.SourceText(
    bytes,
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  source.validate_utf8()
  let overrides : Map[Int32, @native.LexicalGoal] = Map([])
  for rule in rules {
    guard rule is { "offset": Number(offset, ..), "goal": String(name), .. } &&
      offset >= 0.0 &&
      offset < length &&
      offset == offset.to_int().to_double() else {
      abort("invalid explicit goal offset")
    }
    let offset = offset.to_int()
    assert_false(overrides.contains(offset))
    overrides[offset] = goal(name)
  }
  let scanner = @native.Scanner(
    source,
    comments=Collect,
    tokens=true,
    bulk=Scalar,
  )
  let goals : Array[@native.LexicalGoal] = []
  let mut used = 0
  let mut sum = 0UL
  for _ in 0..<=bytes.length() {
    let initial = scanner.peek(goal=Div)
    let target = match overrides.get(initial.span.start) {
      None => @native.LexicalGoal::Div
      Some(goal) => {
        used += 1
        goal
      }
    }
    let token = scanner.next(goal=target)
    assert_true(token.is_valid(source))
    goals.push(target)
    sum = token_hash(sum, token)
    if token.kind == Eof {
      break
    }
  }
  assert_eq(scanner.position(), source.length())
  assert_eq(scanner.diagnostics().length(), 0)
  assert_eq(used, overrides.length())
  let token_checksum = sum
  for comment in scanner.comments() {
    sum = comment_hash(sum, comment)
  }
  {
    id,
    path,
    sha256,
    source,
    goals,
    tokens: scanner.tokens().to_owned(),
    comments: scanner.comments().to_owned(),
    token_checksum,
    full_checksum: sum,
  }
}
