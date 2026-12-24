///|
/// Match the peers' timed boundary and fingerprint an untimed AST.
async fn measure_parser_comparison(
  file : String,
  batch : Int32,
  samples : Int32,
  source_type~ : @ts.SourceType,
) -> Unit {
  assert_true(batch > 0 && samples > 0)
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
  let (items, ast_checksum) = {
    let result = parse()
    result.tree.validate()
    (result.tree.child_count(result.tree.root()), @frontend.checksum(result))
  }
  let elapsed : Array[Double] = Array(capacity=samples)
  for i in 0..<(20 + samples) {
    let begin = @bench.monotonic_clock_start()
    let mut total = 0
    for _ in 0..<batch {
      let result = parse()
      total += result.tree.child_count(result.tree.root())
    }
    let time = @bench.monotonic_clock_end(begin) / batch.to_double()
    assert_eq(total, batch * items)
    if i >= 20 {
      elapsed.push(time)
    }
  }
  let report : Json = {
    "engine": "moonbit-ts",
    "bytes": bytes.length(),
    "input_fnv1a64": @frontend.bytes_checksum(bytes).to_string(),
    "ast_checksum": ast_checksum.to_string(),
    "root_items": items,
    "batch": batch,
    "samples_us": elapsed,
  }
  println(report.stringify())
}
