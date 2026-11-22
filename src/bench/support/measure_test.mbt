///|
/// Require valid fixture statistics.
fn statistics(values : ArrayView[Double]) -> @support.Statistics raise {
  match @support.Statistics::from_samples(values) {
    Some(value) => value
    None => fail("valid samples rejected")
  }
}

///|
test "statistics preserve unsorted raw input and define even median" {
  let input = [4.0, 1.0, 3.0, 2.0]
  let stats = statistics(input[:])
  assert_eq(input, [4.0, 1.0, 3.0, 2.0])
  assert_eq(stats.count, 4)
  assert_eq(stats.min, 1.0)
  assert_eq(stats.median, 2.5)
  assert_eq(stats.mean, 2.5)
  assert_eq(stats.max, 4.0)
}

///|
test "nearest rank quantiles retain upper tail samples" {
  let input = Array::makei(100, i => i.to_double())
  let stats = statistics(input[:])
  assert_eq(stats.p95, 94.0)
  assert_eq(stats.p99, 98.0)
  assert_eq(stats.max, 99.0)
  assert_eq(statistics([0.0]).median, 0.0)
  assert_eq(statistics([1.0, 3.0, 2.0]).median, 2.0)
}

///|
test "invalid durations and empty samples are rejected" {
  assert_true(@support.Statistics::from_samples([]) is None)
  assert_true(@support.Statistics::from_samples([-1.0]) is None)
  assert_true(@support.Statistics::from_samples([@double.infinity]) is None)
  assert_true(@support.Statistics::from_samples([@double.not_a_number]) is None)
}

///|
test "median and mean do not overflow finite positive values" {
  let stats = statistics([@double.max_value, @double.max_value])
  assert_true(stats.median.is_finite())
  assert_true(stats.mean.is_finite())
  assert_eq(stats.median, @double.max_value)
}

///|
test "invalid benchmark options never invoke the callback" {
  let mut calls = 0
  let result = @support.measure(
    "invalid",
    () => {
      calls += 1
      calls
    },
    _ => 0UL,
    samples=0,
  )
  assert_true(result is None)
  assert_eq(calls, 0)
}

///|
test "native sampler consumes each result and records raw observations" {
  let mut calls = 0
  let mut observed = 0
  let result = @support.measure(
    "native-smoke",
    () => {
      calls += 1
      [1, 2, 3]
    },
    value => {
      observed += 1
      value.length().to_uint64()
    },
    warmups=2,
    samples=3,
  )
  match result {
    None => fail("native samples rejected")
    Some(value) => {
      assert_eq(value.raw_samples.length(), 3)
      assert_eq(value.statistics.count, 3)
      assert_eq(value.unit, "microseconds")
      assert_eq(value.checksum, 3UL)
    }
  }
  assert_eq(calls, 5)
  assert_eq(observed, 5)
}
