///|
fn mode_flags(mode : String) -> UInt32 {
  match mode {
    "legacy" => 0U
    "u" => 32U
    "v" => 64U
    _ => abort("invalid mode")
  }
}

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
fn fixture(
  family : String,
  mode : String,
  groups : Int32,
) -> (@ts.RegExpInput, Int32) raise {
  assert_true(groups > 0 && groups <= 16384)
  let text = StringBuilder()
  let peak = if family == "plain" {
    let base = if mode == "v" {
      "(😀|\\uD800\\uDC00)(?:a|\\d{1,3})(?=x)\\1(?:x|y){2,4}?\\u{10FFFF}"
    } else {
      "([a-z])(?:[A-Z]|\\d{1,3})(?=x)\\1(?:x|y){2,4}?\\uD800\\uDC00"
    }
    for _ in 0..<groups {
      text.write_string(base)
    }
    if mode == "v" {
      1
    } else {
      2
    }
  } else if family == "unique" {
    for index in 0..<groups {
      let body = if mode == "v" { "😀|\\uD800\\uDC00" } else { "[a-z]" }
      text.write_string(
        "(?<n\{index}>\{body})\\k<n\{index}>(?=x)(?i-m:a){2,4}?\\uD800\\uDC00",
      )
    }
    if mode == "v" {
      1
    } else {
      2
    }
  } else if family == "duplicate" {
    text.write_string("(?i-m:")
    for index in 0..<groups {
      if index > 0 {
        text.write_string("|")
      }
      text.write_string("(?<shared>a)")
    }
    text.write_string(")\\k<shared>")
    2
  } else {
    abort("invalid family")
  }
  let source = @ts.SourceText(
    @utf8.encode(text.to_string()),
    file_id=@ts.FileId::from_index(23).unwrap(),
    generation=@ts.Generation::from_raw(11UL),
  )
  (
    try! @ts.RegExpInput(
      source,
      { start: 0, end: source.length(), },
      flags=mode_flags(mode),
    ),
    peak,
  )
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
fn time(
  family : String,
  mode : String,
  groups : Int32,
  samples : Int32,
) -> Json raise {
  assert_true(samples > 0 && samples <= 1000)
  let (input, peak) = fixture(family, mode, groups)
  let calibrated = validate(input, groups)
  let work = calibrated.work()
  let expected = observe(calibrated, groups, peak)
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
      value => {
        try! assert_eq(value, expected)
        value
      },
      warmups=20,
      samples~,
    ).unwrap(),
  ]
  {
    "task": "P2-06.03",
    "backend": "native",
    "family": family,
    "mode": mode,
    "source_bytes": input.raw().length(),
    "groups": groups,
    "captures": groups,
    "peak_depth": peak,
    "work": work,
    "measurements": measurements,
    "boundary": "Input/source generation outside timing. Core constructs complete validation results; complete includes metadata/diagnostics/capture/depth/source observation and result release. Plain, unique canonical names and one name in disjoint alternatives are separate corpora. No matching, parser integration, bridge or inferred allocation count.",
  }
}

///|
async fn oracle(path : String) -> Json {
  guard @json.parse(@fs.read_file(path).text()) is { "cases": Array(cases), .. } else {
    abort("oracle cases missing")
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
      abort("invalid oracle case")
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
      max_captures=4096,
    )
    let diagnostics : Array[Json] = result
      .diagnostics()
      .map(issue => {
        (
          {
            "code": "\{Repr(issue.code)}",
            "start": issue.span.start,
            "end": issue.span.end,
          } : Json)
      })
    records.push({
      "index": index,
      "expected_native": expected,
      "status": status_name(result.status()),
      "captures": result.captures(),
      "work": result.work(),
      "peak_depth": result.peak_depth(),
      "source_bytes": source.length(),
      "diagnostics": diagnostics,
    })
  }
  { "task": "P2-06.03", "backend": "native", "records": records }
}

///|
async fn command(expected : Byte) -> Unit {
  let input = @stdio.stdin.read_exactly(1)
  assert_eq(input[0], expected)
}

///|
async fn memory(
  family : String,
  mode : String,
  groups : Int32,
  retained_count : Int32,
) -> Unit {
  assert_true(retained_count > 0 && retained_count <= 65536)
  let (input, peak) = fixture(family, mode, groups)
  let results : Array[@ts.RegExpValidation] = []
  @stdio.stdout.write("ready\n")
  command(b'b')
  let mut checksum = 0UL
  for _ in 0..<retained_count {
    let result = validate(input, groups)
    checksum += observe(result, groups, peak)
    results.push(result)
  }
  let ack : Json = {
    "source_bytes": input.raw().length(),
    "retained_results": results.length(),
    "captures_each": groups,
    "checksum": checksum.to_string(),
  }
  @stdio.stdout.write("built " + ack.stringify() + "\n")
  command(b'r')
  results.clear()
  assert_eq(results.length(), 0)
  @stdio.stdout.write("released\n")
  command(b'q')
  // A real post-snapshot source read keeps the complete input alive across q.
  let final_check = observe(validate(input, groups), groups, peak)
  assert_eq(final_check * retained_count.to_uint64(), checksum)
}

///|
async fn main {
  match @env.args()[1:] {
    ["time", family, mode, groups, samples] =>
      println(
        time(
          family,
          mode,
          @string.parse_int(groups),
          @string.parse_int(samples),
        ).stringify(),
      )
    ["oracle", path] => println(oracle(path).stringify())
    ["memory", family, mode, groups, count] =>
      memory(family, mode, @string.parse_int(groups), @string.parse_int(count))
    _ =>
      abort(
        "regexp_captures_main time <family> <mode> <groups> <samples> | oracle <cases.json> | memory <family> <mode> <groups> <retained-count>",
      )
  }
}
