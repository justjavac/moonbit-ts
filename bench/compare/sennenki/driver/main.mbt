///|
async fn main {
  let (file, batch_text, samples_text, is_module) = match @env.args()[1:] {
    [file, batch, samples] => (file, batch, samples, true)
    [file, batch, samples, "script"] => (file, batch, samples, false)
    _ => abort("compare-sennenki <file> <batch> <samples> [script]")
  }
  guard file.has_suffix(".ts") else {
    fail("sennenki/tsparser 0.1.2 supports .ts and .d.ts")
  }
  let batch = @string.parse_int(batch_text)
  let samples = @string.parse_int(samples_text)
  assert_true(batch > 0 && samples > 0)
  let bytes = @fs.read_file(file).binary()
  let source = @utf8.decode(bytes)
  let script_kind : @tsparser.ScriptKind = if file.has_suffix(".d.ts") {
    TSDeclarations
  } else {
    TS
  }
  let parse = () => {
    let parser = @tsparser.Parser::new(source, script_kind~, is_module~)
    parser.parse_source_file(file, source).stmts.length()
  }
  let items = parse() catch { err => fail(Show::to_string(err)) }
  let times : Array[Double] = Array(capacity=samples)
  for i in 0..<(20 + samples) {
    let start = @bench.monotonic_clock_start()
    let mut observed = 0
    for _ in 0..<batch {
      observed += parse()
    }
    let time = @bench.monotonic_clock_end(start) / batch.to_double()
    assert_eq(observed, batch * items)
    if i >= 20 {
      times.push(time)
    }
  }
  let mut hash = 14695981039346656037UL
  for byte in bytes {
    hash = (hash ^ byte.to_uint64()) * 1099511628211UL
  }
  let report : Json = {
    "engine": "sennenki",
    "bytes": bytes.length(),
    "input_fnv1a64": hash.to_string(),
    "root_items": items,
    "batch": batch,
    "samples_us": times,
  }
  println(report.stringify())
}
