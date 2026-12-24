///|
fn strip_source(bytes : BytesView) -> @source.SourceText {
  @source.SourceText(bytes, file_id=@source.FileId::from_index(0).unwrap())
}

///|
fn expect_ranges(
  bytes : BytesView,
  expected : ArrayView[(@strip.ErasureKind, BytesView)],
) -> Unit raise {
  let source = strip_source(bytes)
  let parsed = @parser.parse(source, lang=TypeScript, tokens=true)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  let ranges = @strip.plan_basic(parsed)
  assert_eq(ranges.length(), expected.length())
  for i, range in ranges {
    let (kind, text) = expected[i]
    assert_eq(range.kind, kind)
    assert_eq(source.slice(range.span).unwrap(), text)
    assert_true(parsed.tree.span(range.owner).start <= range.span.start)
    if i > 0 {
      assert_true(ranges[i - 1].span.end <= range.span.start)
    }
  }
}

///|
test "committed type punctuation around retained comments, unicode and nested angles" {
  let backing = b"prelet x /* : */ : Box<Outer<Inner<\xce\xa9>>>=value >> 1;post"
  expect_ranges(backing[3:backing.length() - 4], [
    (Annotation, b": Box<Outer<Inner<\xce\xa9>>>"),
  ])
}

///|
test "runtime signatures erase receiver and comma while retaining defaults and rest" {
  expect_ranges(
    b"function* f<T extends A = A,>(this: R /* receiver */, x? /* keep */ : T, y: T = init()!, ...z: T[]): T { yield y; }",
    [
      (TypeParameters, b"<T extends A = A,>"),
      (ReceiverParameter, b"this: R /* receiver */,"),
      (OptionalParameter, b"?"),
      (Annotation, b": T"),
      (Annotation, b": T"),
      (NonNull, b"!"),
      (Annotation, b": T[]"),
      (Annotation, b": T"),
    ],
  )
  expect_ranges(b"const f = function(this: R) {};", [
    (ReceiverParameter, b"this: R"),
  ])
}

///|
test "type argument delimiters come from committed split tokens" {
  expect_ranges(
    b"const a = f?.<T>(x); const b = new Box<Box<T>>(); const c = tag<T>`a${x!}`; const d = box<Fn<T>>; const e = f<<T>(x: T) => T>(value);",
    [
      (TypeArguments, b"<T>"),
      (TypeArguments, b"<Box<T>>"),
      (TypeArguments, b"<T>"),
      (NonNull, b"!"),
      (TypeArguments, b"<Fn<T>>"),
      (TypeArguments, b"<<T>(x: T) => T>"),
    ],
  )
}

///|
test "nested assertions, typed arrows and failed lookahead" {
  expect_ranges(
    b"const f = async <T,>(x:T):T => x; const a = (<Box<T>>x! as T) satisfies T; const b = g < x > y; const c = flag ? (x) : y; const d = q << 1;",
    [
      (TypeParameters, b"<T,>"),
      (Annotation, b":T"),
      (Annotation, b":T"),
      (AssertionPrefix, b"<Box<T>>"),
      (NonNull, b"!"),
      (AssertionSuffix, b"as T"),
      (AssertionSuffix, b"satisfies T"),
    ],
  )
}

///|
test "parse errors and a missing TypeScript token table yield no plan" {
  let broken = @parser.parse(
    strip_source(b"const x: = 1"),
    lang=TypeScript,
    tokens=true,
  )
  let error = Ok(@strip.plan_basic(broken)) catch { error => Err(error) }
  assert_true(error is Err(@strip.RangeError::SyntaxErrors))
  let no_tokens = @parser.parse(strip_source(b"let x: T;"), lang=TypeScript)
  let error = Ok(@strip.plan_basic(no_tokens)) catch { error => Err(error) }
  assert_true(error is Err(@strip.RangeError::MissingTokens))
  let js = @parser.parse(strip_source(b"let x = 1;"), lang=JavaScript)
  assert_eq(@strip.plan_basic(js).length(), 0)
}
