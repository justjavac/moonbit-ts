///|
/// Parse a bounded positive decimal CLI argument.
fn positive(text : String) -> Int32? {
  if text.length() == 0 {
    return None
  }
  let mut value = 0
  for i in 0..<text.length() {
    let digit = match text[i] {
      '0' => 0
      '1' => 1
      '2' => 2
      '3' => 3
      '4' => 4
      '5' => 5
      '6' => 6
      '7' => 7
      '8' => 8
      '9' => 9
      _ => return None
    }
    if value > (0x7fffffff - digit) / 10 {
      return None
    }
    value = value * 10 + digit
  }
  if value == 0 {
    None
  } else {
    Some(value)
  }
}

///|
/// Build a fresh primitive buffer.
fn build(count : Int32) -> Array[UInt32] {
  let values : Array[UInt32] = Array(capacity=count)
  for i in 0..<count {
    values.push(i.reinterpret_as_uint())
  }
  values
}

///|
/// Consume every stored element.
fn checksum(values : Array[UInt32]) -> UInt64 {
  let mut result = 0UL
  for i in 0..<values.length() {
    result += values[i].to_uint64()
  }
  result
}

///|
/// Require a successful native measurement.
fn measurement(value : @support.Measurement?) -> @support.Measurement {
  match value {
    Some(value) => value
    None => abort("invalid measurement or inconsistent result")
  }
}

///|
#derive(ToJson)
struct DriverReport {
  schema_version : Int32
  backend : String
  workload : String
  elements : Int32
  measurements : Array[@support.Measurement]
}

///|
#derive(ToJson)
struct StartupReport {
  backend : String
  workload : String
  elements : Int32
  checksum : UInt64
}

///|
fn main {
  let args = @env.args()
  if args[1:] is ["startup"] {
    let values = build(1024)
    let barrier = @bench.Bench()
    barrier.keep(values)
    let report = StartupReport::{
      backend: "native",
      workload: "process-startup-and-single-buffer",
      elements: 1024,
      checksum: checksum(values),
    }
    println(@json.to_json(report).stringify())
    return
  }
  let count = if args.length() > 1 {
    match positive(args[1]) {
      Some(value) if value <= 1_000_000 => value
      _ => abort("elements must be in 1..1000000")
    }
  } else {
    32768
  }
  let samples = if args.length() > 2 {
    match positive(args[2]) {
      Some(value) if value <= 10_000 => value
      _ => abort("samples must be in 1..10000")
    }
  } else {
    300
  }
  let core = measurement(
    @support.measure(
      "primitive-buffer-build",
      () => build(count),
      checksum,
      samples~,
    ),
  )
  let barrier = @bench.Bench()
  let full = measurement(
    @support.measure(
      "primitive-buffer-build-traverse-release",
      () => {
        let values = build(count)
        barrier.keep(values)
        let result = checksum(values)
        barrier.keep(result)
        result
      },
      value => value,
      samples~,
    ),
  )
  let batch = measurement(
    @support.measure(
      "primitive-buffer-batch-10-build-traverse-release",
      () => {
        let mut sum = 0UL
        for _ in 0..<10 {
          let values = build(count)
          barrier.keep(values)
          let result = checksum(values)
          barrier.keep(result)
          sum += result
        }
        sum
      },
      value => value,
      samples~,
    ),
  )
  let report = DriverReport::{
    schema_version: 1,
    backend: "native",
    workload: "driver-validation-not-a-parser",
    elements: count,
    measurements: [core, full, batch],
  }
  println(@json.to_json(report).stringify())
}
