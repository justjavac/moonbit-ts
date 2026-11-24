///|
fn status_name(status : @ts.RegExpStatus) -> String {
  match status {
    Valid => "Valid"
    Invalid => "Invalid"
    Limited => "Limited"
    Unsupported => "Unsupported"
  }
}

///|
fn observe(
  result : @ts.RegExpValidation,
  captures : Int32,
  peak : Int32,
) -> UInt64 raise {
  assert_eq(result.status(), @ts.RegExpStatus::Valid)
  assert_eq(result.diagnostics().length(), 0)
  assert_eq(result.captures(), captures)
  assert_eq(result.peak_depth(), peak)
  let input = result.input()
  assert_eq(input.source().file_id().raw(), 23U)
  assert_eq(input.source().generation().raw(), 11UL)
  input.raw().length().to_uint64() +
  result.work().to_uint64() * 17UL +
  result.captures().to_uint64() * 65537UL +
  result.peak_depth().to_uint64() * 257UL +
  input.flags().to_uint64()
}

///|
fn validate(
  input : @ts.RegExpInput,
  groups : Int32,
) -> @ts.RegExpValidation raise {
  @ts.validate_regexp(
    input,
    max_work=50000000,
    max_depth=64,
    max_captures=groups + 1,
  )
}

///|
fn time(mode : String, groups : Int32, samples : Int32) -> Json raise {
  assert_true(groups > 0 && groups <= 16384)
  assert_true(samples > 0 && samples <= 1000)
  let (flags, base, peak) = match mode {
    "legacy" =>
      (0U, "([a-z])(?:[A-Z]|\\d{1,3})(?=x)\\1(?:x|y){2,4}?\\uD800\\uDC00", 2)
    "u" =>
      (32U, "([a-z])(?:[A-Z]|\\d{1,3})(?=x)\\1(?:x|y){2,4}?\\uD800\\uDC00", 2)
    "v" =>
      (
        64U, "(😀|\\uD800\\uDC00)(?:a|\\d{1,3})(?=x)\\1(?:x|y){2,4}?\\u{10FFFF}",
        1,
      )
    _ => abort("mode must be legacy/u/v")
  }
  let text = StringBuilder()
  for _ in 0..<groups {
    text.write_string(base)
  }
  let source = @ts.SourceText(
    @utf8.encode(text.to_string()),
    file_id=@ts.FileId::from_index(23).unwrap(),
    generation=@ts.Generation::from_raw(11UL),
  )
  let input = @ts.RegExpInput(
    source,
    { start: 0, end: source.length(), },
    flags~,
  )
  let expected = observe(validate(input, groups), groups, peak)
  let measurements = [
    @support.measure(
      "validate-core",
      () => try! validate(input, groups),
      result => try! observe(result, groups, peak),
      warmups=20,
      samples~,
    ).unwrap(),
    @support.measure(
      "validate-observe-release",
      () => try! observe(validate(input, groups), groups, peak),
      actual => {
        try! assert_eq(actual, expected)
        actual
      },
      warmups=20,
      samples~,
    ).unwrap(),
  ]
  {
    "task": "P2-06.02",
    "backend": "native",
    "mode": mode,
    "source_bytes": source.length(),
    "groups": groups,
    "captures": groups,
    "peak_depth": peak,
    "measurements": measurements,
    "boundary": "Representative ordinary regexp grammar only. Source/UTF8 encoding and owning input construction occur before timing. Core constructs a complete validation result before the clock stops; observation and release follow. Complete includes validation, status/diagnostics/capture/depth/source observation and result release. Every parser pass and lookahead is charged. No matching, source loading, parser literal integration, native/JS bridge or allocation count is inferred.",
  }
}

///|
async fn oracle(path : String) -> Json {
  guard @json.parse(@fs.read_file(path).text()) is { "cases": Array(cases), .. } else {
    abort("oracle input cases missing")
  }
  let records : Array[Json] = []
  for index, entry in cases {
    guard entry
      is {
        "pattern": String(pattern),
        "flags": Number(flags, ..),
        "expected_native": String(expected),
        ..
      } else {
      abort("invalid oracle entry")
    }
    assert_true(flags is (0.0 | 32.0 | 64.0))
    let source = @ts.SourceText(
      @utf8.encode(pattern),
      file_id=@ts.FileId::from_index(index).unwrap(),
    )
    let result = @ts.validate_regexp(
      @ts.RegExpInput(
        source,
        { start: 0, end: source.length(), },
        flags=flags.to_int().reinterpret_as_uint(),
      ),
      max_work=1000000,
      max_depth=128,
      max_captures=1024,
    )
    let issues : Array[Json] = result
      .diagnostics()
      .map(diagnostic => {
        (
          {
            "code": "\{Repr(diagnostic.code)}",
            "start": diagnostic.span.start,
            "end": diagnostic.span.end,
          } : Json)
      })
    records.push({
      "index": index,
      "pattern": pattern,
      "flags": flags,
      "expected_native": expected,
      "status": status_name(result.status()),
      "work": result.work(),
      "captures": result.captures(),
      "peak_depth": result.peak_depth(),
      "source_bytes": source.length(),
      "diagnostics": issues,
    })
  }
  { "task": "P2-06.02", "backend": "native", "records": records }
}

///|
async fn main {
  let report = match @env.args()[1:] {
    ["time", mode, groups, samples] =>
      time(mode, @string.parse_int(groups), @string.parse_int(samples))
    ["oracle", path] => oracle(path)
    _ =>
      abort(
        "regexp_basic_main time <legacy|u|v> <groups> <samples> | oracle <cases.json>",
      )
  }
  println(report.stringify())
}
