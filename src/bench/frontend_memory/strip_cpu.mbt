///|
/// Acknowledge batches so an external observer can read counters while this child waits.
async fn strip_cpu_batches(
  file : String,
  rounds : Int32,
  batch_size : Int32,
) -> Unit {
  assert_true(rounds >= 1 && rounds <= 64)
  assert_true(batch_size >= 1 && batch_size <= 64)
  let source = @ts.SourceText(
    @fs.read_file(file).binary(),
    file_id=@ts.FileId::from_index(0).unwrap(),
  )
  let consume = () => {
    let erased = @ts.strip_types(source, lang=TypeScript, source_type=Module)
    @frontend.bytes_checksum(erased.output.unwrap())
  }
  let expected = consume()
  for _ in 0..<20 {
    assert_eq(consume(), expected)
  }
  @stdio.stdout.write("ready\n")
  for index in 0..<rounds {
    command(b'b')
    let times : Array[Double] = Array(capacity=batch_size)
    for _ in 0..<batch_size {
      let start = @bench.monotonic_clock_start()
      let value = consume()
      let elapsed = @bench.monotonic_clock_end(start)
      assert_eq(value, expected)
      times.push(elapsed)
    }
    let report : Json = {
      "batch": index + 1,
      "checksum": expected.to_string(),
      "samples_us": times,
    }
    @stdio.stdout.write(report.stringify() + "\n")
  }
  command(b'q')
}
