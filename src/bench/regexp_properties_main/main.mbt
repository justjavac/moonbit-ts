///|
fn flags(mode : String) -> UInt32 {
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
fn input(bytes : Bytes, mask : UInt32, id : Int32) -> @ts.RegExpInput raise {
  let source = @ts.SourceText(
    bytes,
    file_id=@ts.FileId::from_index(id).unwrap(),
    generation=@ts.Generation::from_raw(11UL),
  )
  @ts.RegExpInput(source, { start: 0, end: source.length(), }, flags=mask)
}

///|
fn validate(input : @ts.RegExpInput) -> @ts.RegExpValidation raise {
  @ts.validate_regexp(
    input,
    max_work=1000000000,
    max_depth=128,
    max_captures=4096,
  )
}

///|
fn observe(result : @ts.RegExpValidation, expected : String) -> UInt64 raise {
  assert_eq(status_name(result.status()), expected)
  assert_eq(result.captures(), 0)
  assert_eq(result.peak_depth(), 0)
  assert_eq(result.input().source().generation().raw(), 11UL)
  let mut checksum = result.work().to_uint64() * 17UL +
    result.input().raw().length().to_uint64() +
    result.input().flags().to_uint64()
  for issue in result.diagnostics() {
    assert_eq(issue.code, @ts.RegExpCode::InvalidProperty)
    checksum += issue.span.start.to_uint64() * 257UL +
      issue.span.end.to_uint64()
  }
  checksum
}

///|
async fn oracle(path : String) -> Json {
  guard @json.parse(@fs.read_file(path).text()) is { "cases": Array(cases), .. } else {
    abort("case registry absent")
  }
  let records : Array[Json] = []
  for index, entry in cases {
    guard entry
      is {
        "pattern": String(pattern),
        "flags": Number(mask, ..),
        "expected_native": String(expected),
        ..
      } else {
      abort("case fields absent")
    }
    let result = @ts.validate_regexp(
      input(@utf8.encode(pattern), mask.to_int().reinterpret_as_uint(), index),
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
      "status": status_name(result.status()),
      "expected_native": expected,
      "captures": result.captures(),
      "work": result.work(),
      "peak_depth": result.peak_depth(),
      "source_bytes": result.input().raw().length(),
      "diagnostics": diagnostics,
    })
  }
  { "task": "P2-06.04", "backend": "native", "records": records }
}

///|
async fn timing(
  path : String,
  mode : String,
  expected : String,
  samples : Int32,
) -> Json {
  let source_input = input(@fs.read_file(path).binary(), flags(mode), 23)
  let calibrated = validate(source_input)
  let work = calibrated.work()
  let expected_checksum = observe(calibrated, expected)
  let measurements = [
    @support.measure(
      "validate-core",
      () => try! validate(source_input),
      result => try! observe(result, expected),
      samples~,
      warmups=20,
    ).unwrap(),
    @support.measure(
      "validate-observe-release",
      () => try! observe(validate(source_input), expected),
      value => {
        try! assert_eq(value, expected_checksum)
        value
      },
      samples~,
      warmups=20,
    ).unwrap(),
  ]
  {
    "task": "P2-06.04",
    "backend": "native",
    "fixture": path,
    "mode": mode,
    "status": expected,
    "source_bytes": source_input.raw().length(),
    "work": work,
    "measurements": measurements,
    "boundary": "File/source/input creation and calibration outside timing; core constructs full Validation, complete includes observation/release. Actual input work and all raw samples retained. No matching or parser-literal throughput inferred.",
  }
}

///|
async fn command(byte : Byte) -> Unit {
  assert_eq(@stdio.stdin.read_exactly(1)[0], byte)
}

///|
async fn memory(
  path : String,
  mode : String,
  expected : String,
  count : Int32,
) -> Unit {
  assert_true(count > 0 && count <= 65536)
  let source_input = input(@fs.read_file(path).binary(), flags(mode), 23)
  let retained : Array[@ts.RegExpValidation] = []
  @stdio.stdout.write("ready\n")
  command(b'b')
  let mut checksum = 0UL
  for _ in 0..<count {
    let result = validate(source_input)
    checksum += observe(result, expected)
    retained.push(result)
  }
  @stdio.stdout.write(
    "built " +
    (
      {
        "source_bytes": source_input.raw().length(),
        "retained_results": retained.length(),
        "checksum": checksum.to_string(),
      } : Json).stringify() +
    "\n",
  )
  command(b'r')
  retained.clear()
  assert_eq(retained.length(), 0)
  @stdio.stdout.write("released\n")
  command(b'q')
  // This actual read after all OS snapshots retains the original source/input.
  assert_eq(
    observe(validate(source_input), expected) * count.to_uint64(),
    checksum,
  )
}

///|
async fn main {
  match @env.args()[1:] {
    ["oracle", path] => println(oracle(path).stringify())
    ["time", path, mode, expected, samples] =>
      println(
        timing(path, mode, expected, @string.parse_int(samples)).stringify(),
      )
    ["memory", path, mode, expected, count] =>
      memory(path, mode, expected, @string.parse_int(count))
    _ =>
      abort(
        "regexp_properties_main oracle <cases> | time <fixture> <mode> <status> <samples> | memory <fixture> <mode> <status> <count>",
      )
  }
}
