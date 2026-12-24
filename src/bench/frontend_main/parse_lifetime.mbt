///|
/// Hold parse results until the batch completes so their release can be timed.
async fn measure_parse_lifetime(
  file : String,
  batch : Int32,
  samples : Int32,
  source_type~ : @ts.SourceType,
) -> Unit {
  assert_true(batch > 0 && batch <= 64 && samples > 0 && samples <= 1000)
  let bytes = @fs.read_file(file).binary()
  let source = @ts.SourceText(bytes, file_id=@ts.FileId::from_index(0).unwrap())
  let lang : @ts.Lang = if file.has_suffix(".tsx") { Tsx } else { TypeScript }
  let declaration_file = file.has_suffix(".d.ts")
  let parse = () => {
    let result = @ts.parse(
      source,
      lang~,
      source_type~,
      comments=Skip,
      declaration_file~,
    )
    if result.has_errors() {
      fail("\{Repr(result.diagnostics())}")
    }
    result
  }
  let items = {
    let result = parse()
    result.tree.validate()
    result.tree.child_count(result.tree.root())
  }
  let held : FixedArray[@ts.ParseResult?] = FixedArray::make(batch, None)
  let parse_us : Array[Double] = Array(capacity=samples)
  let release_us : Array[Double] = Array(capacity=samples)
  for sample in 0..<(samples + 20) {
    let begin = @bench.monotonic_clock_start()
    let mut observed = 0
    for i in 0..<batch {
      let result = parse()
      observed += result.tree.child_count(result.tree.root())
      held[i] = Some(result)
    }
    let parse_time = @bench.monotonic_clock_end(begin)
    let release_start = @bench.monotonic_clock_start()
    for i in 0..<batch {
      held[i] = None
    }
    let release_time = @bench.monotonic_clock_end(release_start)
    assert_eq(observed, batch * items)
    if sample >= 20 {
      parse_us.push(parse_time / batch.to_double())
      release_us.push(release_time / batch.to_double())
    }
  }
  let report : Json = {
    "bytes": bytes.length(),
    "input_fnv1a64": @frontend.bytes_checksum(bytes).to_string(),
    "root_items": items,
    "batch": batch,
    "parse_us": parse_us,
    "release_us": release_us,
  }
  println(report.stringify())
}
