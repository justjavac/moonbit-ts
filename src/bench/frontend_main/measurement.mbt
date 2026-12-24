///|
/// Keep both the AST and byte output alive through the core clock boundary.
#valtype
priv struct Emitted {
  result : @ts.ParseResult
  output : Bytes
}

///|
fn emit_result(parse : () -> @ts.ParseResult) -> Emitted {
  let result = parse()
  let output = try! @ts.print(result.tree, comments=result.comments())
  { result, output, }
}

///|
fn Emitted::checksum(self : Emitted) -> UInt64 {
  @frontend.checksum(self.result) ^ @frontend.bytes_checksum(self.output)
}

///|
fn measure_frontend(
  parse : () -> @ts.ParseResult,
  samples : Int32,
  observe_emit_tree~ : Bool,
) -> Array[@support.Measurement] {
  let core = @support.measure("parse-core", parse, @frontend.checksum, samples~).unwrap()
  let full = @support.measure(
    "parse-consume-release",
    () => @frontend.checksum(parse()),
    value => value,
    samples~,
  ).unwrap()
  let emit = @support.measure(
    "parse-print-core",
    () => emit_result(parse),
    Emitted::checksum,
    samples~,
  ).unwrap()
  // The earlier per-feature reports consumed only emitted bytes inside this clock.
  let consume_emit = if observe_emit_tree {
    () => emit_result(parse).checksum()
  } else {
    () => @frontend.bytes_checksum(emit_result(parse).output)
  }
  let emitted_full = @support.measure(
    "parse-print-consume-release",
    consume_emit,
    value => value,
    samples~,
  ).unwrap()
  let batch = @support.measure(
    "batch10-parse-consume-release",
    () => {
      let mut sum = 0UL
      for _ in 0..<10 {
        sum += @frontend.checksum(parse())
      }
      sum
    },
    value => value,
    samples~,
  ).unwrap()
  [core, full, emit, emitted_full, batch]
}
