///|
/// One layout/capacity experiment on a synthetic logical AST.
#derive(ToJson)
pub(all) struct Report {
  schema_version : Int32
  backend : String
  workload : String
  layout : String
  groups : Int32
  node_count : Int32
  reserve_percent : Int32
  buffers : Array[BufferReport]
  measurements : Array[@support.Measurement]
}

///|
/// Drop one uniquely owned result inside the measured call.
#owned(value)
#inline(never)
fn[T] drop_value(value : T) -> Unit {
  ignore(value)
}

///|
/// Time destruction with creation and fingerprint checking outside the clock.
fn[T : Store] destruction(
  name : String,
  factory : () -> T,
  groups : Int32,
  samples : Int32,
) -> @support.Measurement {
  let raw : Array[Double] = Array(capacity=samples)
  let mut checksum = 0UL
  for _ in 0..<50 {
    let value = factory()
    populate(value, groups)
    drop_value(value)
  }
  for _ in 0..<samples {
    let value = factory()
    populate(value, groups)
    checksum = fingerprint(value, true)
    let stamp = @bench.monotonic_clock_start()
    drop_value(value)
    raw.push(@bench.monotonic_clock_end(stamp))
  }
  {
    name,
    unit: "microseconds",
    warmups: 50,
    statistics: @support.Statistics::from_samples(raw[:]).unwrap(),
    raw_samples: raw,
    checksum,
  }
}

///|
fn[T : Store] experiment(
  layout : String,
  groups : Int32,
  reserve_percent : Int32,
  samples : Int32,
  factory : () -> T,
  buffers : (T) -> Array[BufferReport],
) -> Report {
  let build = () => {
    let value = factory()
    populate(value, groups)
    value
  }
  let fresh = @support.measure(
    "build-core",
    build,
    value => value.walk(true),
    samples~,
  ).unwrap()
  let prepared = build()
  let hot = @support.measure(
    "walk-without-spans",
    () => prepared.walk(false),
    value => value,
    samples~,
  ).unwrap()
  let cold = @support.measure(
    "walk-with-spans",
    () => prepared.walk(true),
    value => value,
    samples~,
  ).unwrap()
  let barrier = @bench.Bench()
  let full = @support.measure(
    "build-walk-release",
    () => {
      let value = build()
      let checksum = value.walk(true)
      barrier.keep(checksum)
      checksum
    },
    value => value,
    samples~,
  ).unwrap()
  let scratch = factory()
  let reused = @support.measure(
    "reset-rebuild-core",
    () => {
      scratch.clear()
      populate(scratch, groups)
      scratch
    },
    value => value.walk(true),
    samples~,
  ).unwrap()
  let released = destruction("release-only", factory, groups, samples)
  {
    schema_version: 2,
    backend: "native",
    workload: "synthetic-logical-ast-layout-not-parser",
    layout,
    groups,
    node_count: prepared.count(),
    reserve_percent,
    buffers: buffers(prepared),
    measurements: [fresh, hot, cold, full, reused, released],
  }
}

///|
/// Run bounded, native-only construction and lifetime experiments.
///
/// Valid layouts are typed, soa and interleaved. Each group contains thirteen
/// nodes; a shared Program node completes the graph. Reservation may be 0%,
/// 50%, 100% or 200%. Input validation happens before buffer multiplication.
pub fn run(
  layout : String,
  groups : Int32,
  reserve_percent : Int32,
  samples : Int32,
) -> Report? {
  if groups < 1 ||
    groups > 100_000 ||
    samples < 1 ||
    samples > 10_000 ||
    !(reserve_percent == 0 ||
    reserve_percent == 50 ||
    reserve_percent == 100 ||
    reserve_percent == 200) {
    return None
  }
  let nodes = (groups * 13 + 1) * reserve_percent / 100
  let typed_extras = groups * 9 * reserve_percent / 100
  let raw_extras = groups * 17 * reserve_percent / 100
  match layout {
    "compact" =>
      Some(
        experiment(
          layout,
          groups,
          reserve_percent,
          samples,
          () => Compact(nodes, raw_extras),
          value => value.buffers(nodes, raw_extras),
        ),
      )
    "typed" =>
      Some(
        experiment(
          layout,
          groups,
          reserve_percent,
          samples,
          () => Typed(nodes, typed_extras),
          value => value.buffers(nodes, typed_extras),
        ),
      )
    "soa" =>
      Some(
        experiment(
          layout,
          groups,
          reserve_percent,
          samples,
          () => Soa(nodes, raw_extras),
          value => value.buffers(nodes, raw_extras),
        ),
      )
    "interleaved" =>
      Some(
        experiment(
          layout,
          groups,
          reserve_percent,
          samples,
          () => Interleaved(nodes, raw_extras),
          value => value.buffers(nodes, raw_extras),
        ),
      )
    _ => None
  }
}
