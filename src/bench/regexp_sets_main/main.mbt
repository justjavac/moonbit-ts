///|
fn fixture(
  family : String,
  count : Int32,
) -> (@ts.RegExpInput, @ts.RegExpStatus, Int32) raise {
  assert_true(count > 0 && count <= 16384)
  let text = StringBuilder()
  let (status, peak) = if family == "nested" {
    for _ in 0..<count {
      text.write_string("[")
    }
    text.write_string("\\q{a}")
    for _ in 0..<count {
      text.write_string("]")
    }
    (@ts.RegExpStatus::Valid, count)
  } else {
    let pattern = match family {
      "flat" | "invalid" => "[[a-z]&&\\p{ASCII}][\\q{a|b}]"
      "strings" => "[\\q{ab|😀|\\uD800\\uDC00}&&\\p{RGI_Emoji}]"
      "negative" => "[^\\q{a|b}--\\p{RGI_Emoji}]"
      _ => abort("invalid family")
    }
    for _ in 0..<count {
      text.write_string(pattern)
    }
    if family == "invalid" {
      text.write_string("[^\\q{ab}]")
      (@ts.RegExpStatus::Invalid, 2)
    } else {
      (@ts.RegExpStatus::Valid, if family == "flat" { 2 } else { 1 })
    }
  }
  let source = @ts.SourceText(
    @utf8.encode(text.to_string()),
    file_id=@ts.FileId::from_index(31).unwrap(),
    generation=@ts.Generation::from_raw(11UL),
  )
  (
    @ts.RegExpInput(source, { start: 0, end: source.length(), }, flags=64U),
    status,
    peak,
  )
}

///|
fn validate(
  input : @ts.RegExpInput,
  depth : Int32,
) -> @ts.RegExpValidation raise {
  @ts.validate_regexp(
    input,
    max_work=1000000000,
    max_depth=depth,
    max_captures=0,
  )
}

///|
fn observe(
  result : @ts.RegExpValidation,
  status : @ts.RegExpStatus,
  peak : Int32,
) -> UInt64 raise {
  assert_eq(result.status(), status)
  assert_eq(result.peak_depth(), peak)
  assert_eq(result.captures(), 0)
  assert_eq(result.input().source().generation().raw(), 11UL)
  assert_eq(result.input().flags(), 64U)
  let mut checksum = result.work().to_uint64() * 17UL +
    result.input().raw().length().to_uint64() +
    peak.to_uint64()
  if status == @ts.RegExpStatus::Valid {
    assert_eq(result.diagnostics().length(), 0)
  } else {
    assert_eq(result.diagnostics().length(), 1)
    assert_eq(
      result.diagnostics()[0].code,
      @ts.RegExpCode::InvalidStringNegation,
    )
  }
  for issue in result.diagnostics() {
    checksum += issue.span.start.to_uint64() * 257UL +
      issue.span.end.to_uint64()
  }
  checksum
}

///|
fn timing(family : String, count : Int32, samples : Int32) -> Json raise {
  let (source_input, status, peak) = fixture(family, count)
  let calibrated = validate(source_input, peak)
  let work = calibrated.work()
  let expected = observe(calibrated, status, peak)
  let measurements = [
    @support.measure(
      "validate-core",
      () => try! validate(source_input, peak),
      result => try! observe(result, status, peak),
      warmups=20,
      samples~,
    ).unwrap(),
    @support.measure(
      "validate-observe-release",
      () => try! observe(validate(source_input, peak), status, peak),
      value => {
        try! assert_eq(value, expected)
        value
      },
      warmups=20,
      samples~,
    ).unwrap(),
  ]
  {
    "task": "P2-06.05",
    "backend": "native",
    "family": family,
    "count": count,
    "source_bytes": source_input.raw().length(),
    "work": work,
    "peak_depth": peak,
    "status": "\{Repr(status)}",
    "measurements": measurements,
    "boundary": "Input/fixture and calibration outside timing; core constructs complete validation, complete includes observation/release. Explicit full v grammar workloads, no regexp matching.",
  }
}

///|
async fn command(expected : Byte) -> Unit {
  assert_eq(@stdio.stdin.read_exactly(1)[0], expected)
}

///|
async fn memory(family : String, count : Int32, retained_count : Int32) -> Unit {
  assert_true(retained_count > 0 && retained_count <= 65536)
  let (source_input, status, peak) = fixture(family, count)
  let retained : Array[@ts.RegExpValidation] = []
  @stdio.stdout.write("ready\n")
  command(b'b')
  let mut checksum = 0UL
  for _ in 0..<retained_count {
    let result = validate(source_input, peak)
    checksum += observe(result, status, peak)
    retained.push(result)
  }
  @stdio.stdout.write(
    "built " +
    (
      {
        "source_bytes": source_input.raw().length(),
        "retained_results": retained.length(),
        "peak_depth": peak,
        "checksum": checksum.to_string(),
      } : Json).stringify() +
    "\n",
  )
  command(b'r')
  retained.clear()
  assert_eq(retained.length(), 0)
  @stdio.stdout.write("released\n")
  command(b'q')
  assert_eq(
    observe(validate(source_input, peak), status, peak) *
    retained_count.to_uint64(),
    checksum,
  )
}

///|
async fn main {
  match @env.args()[1:] {
    ["time", family, count, samples] =>
      println(
        timing(family, @string.parse_int(count), @string.parse_int(samples)).stringify(),
      )
    ["memory", family, count, retained_count] =>
      memory(
        family,
        @string.parse_int(count),
        @string.parse_int(retained_count),
      )
    _ =>
      abort(
        "regexp_sets_main time <flat|nested|strings|negative|invalid> <count> <samples> | memory <family> <count> <retained-count>",
      )
  }
}
