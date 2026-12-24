///|
#derive(ToJson)
struct Statistics {
  count : Int32
  min : Double
  median : Double
  mean : Double
  p95 : Double
  p99 : Double
  max : Double
}

///|
#derive(ToJson)
struct Measurement {
  name : String
  unit : String
  warmups : Int32
  statistics : Statistics
  raw_samples : Array[Double]
  checksum : UInt64
}

///|
#derive(ToJson)
struct Report {
  backend : String
  ok : Bool
  engine : String
  file : String
  mode : String
  source_type : String
  declaration_file : Bool
  source_bytes : Int32
  output_bytes : Int32
  source_checksum : UInt64
  output_checksum : UInt64
  measurements : Array[Measurement]
  error : String
}

///|
fn fnv1a(bytes : BytesView) -> UInt64 {
  for byte in bytes; hash = 0xcbf29ce484222325UL {
    continue (hash ^ byte.to_uint64()) * 0x100000001b3UL
  } nobreak {
    hash
  }
}

///|
/// Same median, nearest-rank quantile and online mean definitions as bench/support.
fn statistics(values : ArrayView[Double]) -> Statistics raise {
  let count = values.length()
  assert_true(count > 0 && count <= 10_000)
  let sorted : Array[Double] = Array(capacity=count)
  let mut mean = 0.0
  for i in 0..<count {
    let value = values[i]
    assert_true(value.is_finite() && value >= 0.0)
    sorted.push(value)
    mean = mean + (value - mean) / (i + 1).to_double()
  }
  sorted.sort()
  let middle = count / 2
  let median = if count % 2 == 0 {
    let lower = sorted[middle - 1]
    lower + (sorted[middle] - lower) / 2.0
  } else {
    sorted[middle]
  }
  {
    count,
    min: sorted[0],
    median,
    mean,
    p95: sorted[(count * 95 + 99) / 100 - 1],
    p99: sorted[(count * 99 + 99) / 100 - 1],
    max: sorted[count - 1],
  }
}

///|
/// Measure with result construction inside the interval and inspection outside,
/// keeping the result alive until after inspection.
fn[T] measure(
  name : String,
  operation : () -> T,
  inspect_result : (T) -> UInt64,
  samples : Int32,
) -> Measurement raise {
  let barrier = @bench.Bench()
  for _ in 0..<20 {
    let value = operation()
    barrier.keep(value)
    let checksum = inspect_result(value)
    barrier.keep(checksum)
  }
  let values : Array[Double] = Array(capacity=samples)
  let mut expected : UInt64? = None
  for _ in 0..<samples {
    let stamp = @bench.monotonic_clock_start()
    let value = operation()
    let elapsed = @bench.monotonic_clock_end(stamp)
    barrier.keep(value)
    let checksum = inspect_result(value)
    match expected {
      None => expected = Some(checksum)
      Some(previous) => assert_eq(previous, checksum)
    }
    barrier.keep(checksum)
    values.push(elapsed)
  }
  {
    name,
    unit: "microseconds",
    warmups: 20,
    statistics: statistics(values[:]),
    raw_samples: values,
    checksum: expected.unwrap(),
  }
}

///|
fn print_rejection(
  file : String,
  goal : String,
  declaration_file : Bool,
  bytes : Bytes,
  error : String,
) -> Unit {
  let report : Report = {
    backend: "native",
    ok: false,
    engine: "unmbt/ts-strip",
    file,
    mode: "strip_utf8",
    source_type: goal,
    declaration_file,
    source_bytes: bytes.length(),
    output_bytes: 0,
    source_checksum: fnv1a(bytes),
    output_checksum: 0UL,
    measurements: [],
    error,
  }
  println(@json.to_json(report).stringify())
}

///|
async fn main {
  let args = @env.args()[1:]
  guard args is ["strip-bench", file, goal, sample_text, .. options] else {
    abort("strip-bench <file> <goal> <samples> [--declaration-file]")
  }
  let declaration_file = match options {
    [] => false
    ["--declaration-file"] => true
    _ => abort("strip-bench <file> <goal> <samples> [--declaration-file]")
  }
  let samples = @string.parse_int(sample_text)
  assert_true(samples >= 1 && samples <= 1000)
  let bytes = @fs.read_file(file).binary()
  // unmbt/ts-strip exposes strip_utf8(Bytes) without source-goal or declaration-file
  // parameters; goal and declaration_file above are echoed for report traceability.
  let reference : Bytes = try {
    @ts_strip.strip_utf8(bytes)
  } catch {
    err => {
      print_rejection(file, goal, declaration_file, bytes, Show::to_string(err))
      return
    }
  }
  let core = measure(
    "strip-utf8-core",
    () => try! @ts_strip.strip_utf8(bytes),
    out => fnv1a(out),
    samples,
  )
  let full = measure(
    "strip-utf8-consume-release",
    () => fnv1a(try! @ts_strip.strip_utf8(bytes)),
    n => n,
    samples,
  )
  assert_eq(core.checksum, full.checksum)
  let report : Report = {
    backend: "native",
    ok: true,
    engine: "unmbt/ts-strip",
    file,
    mode: "strip_utf8",
    source_type: goal,
    declaration_file,
    source_bytes: bytes.length(),
    output_bytes: reference.length(),
    source_checksum: fnv1a(bytes),
    output_checksum: core.checksum,
    measurements: [core, full],
    error: "",
  }
  println(@json.to_json(report).stringify())
}
