///|
/// Statistics derived from unmodified nonnegative microsecond samples.
///
/// Median uses the midpoint for even counts; p95 and p99 use nearest rank.
/// Raw samples are retained separately and are never trimmed or winsorized.
#derive(Debug, ToJson)
pub(all) struct Statistics {
  count : Int32
  min : Double
  median : Double
  mean : Double
  p95 : Double
  p99 : Double
  max : Double
}

///|
/// Compute statistics without mutating the input.
///
/// Empty, negative, nonfinite or more than 10,000 samples return None.
pub fn Statistics::from_samples(values : ArrayView[Double]) -> Statistics? {
  let count = values.length()
  if count == 0 || count > 10_000 {
    return None
  }
  let sorted : Array[Double] = Array(capacity=count)
  let mut mean = 0.0
  for i in 0..<count {
    let value = values[i]
    if !value.is_finite() || value < 0.0 {
      return None
    }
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
  Some({
    count,
    min: sorted[0],
    median,
    mean,
    p95: sorted[(count * 95 + 99) / 100 - 1],
    p99: sorted[(count * 99 + 99) / 100 - 1],
    max: sorted[count - 1],
  })
}

///|
/// A native operation measured before result inspection, with all raw samples.
///
/// The callback must finish constructing its result before returning. Inspect
/// runs after the clock stops; keep the returned object alive to exclude release
/// from this interval. A callback that returns only a checksum can include its
/// internal construction, traversal and release in the measured interval.
#derive(Debug, ToJson)
pub(all) struct Measurement {
  name : String
  unit : String
  warmups : Int32
  statistics : Statistics
  raw_samples : Array[Double]
  checksum : UInt64
}

///|
/// Measure an operation using the native core monotonic clock.
///
/// Invalid counts return None before calling either callback. The observer
/// must validate or consume the actual result, not trigger delayed core work.
pub fn[T] measure(
  name : String,
  operation : () -> T,
  inspect_result : (T) -> UInt64,
  warmups~ : Int32 = 50,
  samples~ : Int32 = 300,
) -> Measurement? {
  if warmups < 0 || warmups > 100_000 || samples < 1 || samples > 10_000 {
    return None
  }
  let barrier = @bench.Bench()
  for _ in 0..<warmups {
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
      Some(previous) => if previous != checksum { return None }
    }
    barrier.keep(checksum)
    values.push(elapsed)
  }
  match Statistics::from_samples(values[:]) {
    None => None
    Some(statistics) => {
      let checksum = match expected {
        Some(value) => value
        None => 0UL
      }
      Some({
        name,
        unit: "microseconds",
        warmups,
        statistics,
        raw_samples: values,
        checksum,
      })
    }
  }
}
