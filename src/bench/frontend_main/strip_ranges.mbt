///|
fn erasure_checksum(ranges : Array[@strip.Erasure]) -> UInt64 {
  for range in ranges; checksum = 0UL {
    let start = range.span.start.to_uint64()
    let end = range.span.end.to_uint64()
    continue (checksum * 16777619UL) ^ (start << 32) ^ end
  } nobreak {
    checksum
  }
}

///|
async fn measure_strip_ranges(file : String, samples : Int32) -> Unit {
  let bytes = @fs.read_file(file).binary()
  let source = @ts.SourceText(bytes, file_id=@ts.FileId::from_index(0).unwrap())
  let parsed = @ts.parse(source, lang=TypeScript, comments=Skip, tokens=true)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  let ranges = @strip.plan_basic(parsed)
  let parse_without_tokens = @support.measure(
    "parse-core-tokens-off",
    () => @ts.parse(source, lang=TypeScript, comments=Skip),
    result => result.tree.node_count().to_uint64(),
    warmups=20,
    samples~,
  ).unwrap()
  let parse_with_tokens = @support.measure(
    "parse-core-tokens-on",
    () => @ts.parse(source, lang=TypeScript, comments=Skip, tokens=true),
    result => result.tree.node_count().to_uint64(),
    warmups=20,
    samples~,
  ).unwrap()
  let planning = @support.measure(
    "plan-core-retained-parse",
    () => try! @strip.plan_basic(parsed),
    erasure_checksum,
    warmups=20,
    samples~,
  ).unwrap()
  let plan_and_release = @support.measure(
    "parse-plan-consume-release",
    () => {
      let result = @ts.parse(
        source,
        lang=TypeScript,
        comments=Skip,
        tokens=true,
      )
      erasure_checksum(try! @strip.plan_basic(result))
    },
    value => value,
    warmups=20,
    samples~,
  ).unwrap()
  let measurements = [
    parse_without_tokens, parse_with_tokens, planning, plan_and_release,
  ]
  assert_eq(parse_without_tokens.checksum, parse_with_tokens.checksum)
  assert_eq(planning.checksum, plan_and_release.checksum)
  let report : Json = {
    "backend": "native",
    "file": file,
    "input_checksum": @json.to_json(@frontend.bytes_checksum(bytes)),
    "source_bytes": source.length(),
    "nodes": parsed.tree.node_count(),
    "tokens": parsed.tokens().length(),
    "ranges": ranges.length(),
    "measurements": @json.to_json(measurements),
  }
  println(report.stringify())
}
