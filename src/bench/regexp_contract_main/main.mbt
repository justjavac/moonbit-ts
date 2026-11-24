///|
fn mode_value(mode : @ts.RegExpMode) -> UInt64 {
  match mode {
    Legacy => 0UL
    Unicode => 1UL
    UnicodeSets => 2UL
  }
}

///|
fn observe(input : @ts.RegExpInput) -> UInt64 {
  let bytes = input.raw()
  input.span().length().unwrap().to_uint64() +
  input.span().start.to_uint64() +
  input.flags().to_uint64() * 257UL +
  mode_value(input.mode()) * 65537UL +
  input.source().file_id().raw().to_uint64() * 17UL +
  input.source().generation().raw() * 19UL +
  bytes.length().to_uint64() +
  bytes[0].to_uint64() +
  bytes[bytes.length() - 1].to_uint64()
}

///|
fn prepare(source : @ts.SourceText, iterations : Int32) -> UInt64 raise {
  let flags : Array[UInt32] = [0U, 1U, 2U, 4U, 8U, 16U, 32U, 64U]
  let mut checksum = 0UL
  for index in 0..<iterations {
    let input = @ts.RegExpInput(
      source,
      { start: 0, end: source.length(), },
      flags=flags[index % 8],
    )
    checksum += observe(input)
  }
  checksum
}

///|
fn expected(source_bytes : Int32, iterations : Int32) -> UInt64 {
  let flags : Array[UInt64] = [0UL, 1UL, 2UL, 4UL, 8UL, 16UL, 32UL, 64UL]
  let mut checksum = 0UL
  for index in 0..<iterations {
    let flag = flags[index % 8]
    let character_mode = if flag == 32UL {
      1UL
    } else if flag == 64UL {
      2UL
    } else {
      0UL
    }
    checksum += source_bytes.to_uint64() * 2UL +
      flag * 257UL +
      character_mode * 65537UL +
      3UL * 17UL +
      7UL * 19UL +
      194UL
  }
  checksum
}

///|
fn read_input(input : @ts.RegExpInput, iterations : Int32) -> UInt64 {
  let mut checksum = 0UL
  for _ in 0..<iterations {
    checksum += observe(input)
  }
  checksum
}

///|
fn budget_steps(iterations : Int32) -> UInt64 raise {
  let mut budget = @regexpbudget.Budget::new(iterations * 3, 1, iterations)
  for _ in 0..<iterations {
    budget = budget.enter().capture().leave()
  }
  assert_eq(budget.depth, 0)
  assert_eq(budget.used, iterations * 3)
  assert_eq(budget.captures, iterations)
  budget.used.to_uint64() * 65537UL + budget.captures.to_uint64()
}

///|
fn main raise {
  guard @env.args()[1:] is [size, count, samples] else {
    abort("regexp_contract_main <source-bytes> <iterations> <samples>")
  }
  let size = @string.parse_int(size)
  let count = @string.parse_int(count)
  let samples = @string.parse_int(samples)
  assert_true(size >= 1 && size <= 1048576)
  assert_true(count >= 1 && count <= 65536)
  assert_true(samples >= 1 && samples <= 1000)
  let characters : Array[Byte] = Array(capacity=size)
  for _ in 0..<size {
    characters.push(b'a')
  }
  let source = @ts.SourceText(
    Bytes::from_array(characters),
    file_id=@ts.FileId::from_index(3).unwrap(),
    generation=@ts.Generation::from_raw(7UL),
  )
  let wanted = expected(size, count)
  assert_eq(prepare(source, count), wanted)
  let input = @ts.RegExpInput(source, { start: 0, end: size, }, flags=32U)
  let read_expected = observe(input) * count.to_uint64()
  let budget_expected = (count * 3).to_uint64() * 65537UL + count.to_uint64()
  let measurements = [
    @support.measure(
      "input-prepare-observe-release",
      () => try! prepare(source, count),
      actual => {
        try! assert_eq(actual, wanted)
        actual
      },
      warmups=20,
      samples~,
    ).unwrap(),
    @support.measure(
      "input-read-observe",
      () => read_input(input, count),
      actual => {
        try! assert_eq(actual, read_expected)
        actual
      },
      warmups=20,
      samples~,
    ).unwrap(),
    @support.measure(
      "budget-enter-capture-leave",
      () => try! budget_steps(count),
      actual => {
        try! assert_eq(actual, budget_expected)
        actual
      },
      warmups=20,
      samples~,
    ).unwrap(),
  ]
  let report : Json = {
    "task": "P2-06.01",
    "backend": "native",
    "source_bytes": size,
    "iterations_per_sample": count,
    "flag_variants": 8,
    "measurements": measurements,
    "grammar_completed": false,
    "boundary": "Source/fixture creation before timing. Input batch constructs validated owning span/mode values and observes every metadata field plus raw-view length/end bytes. Read uses a retained input. Budget batch includes checked enter/capture/leave and consumed counters. No full raw-byte checksum, UTF8 or pattern grammar validation, regex matching, parser throughput, native/JS bridge or inferred allocation count.",
  }
  println(report.stringify())
}
