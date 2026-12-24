///|
/// Prepare syntactically valid hostile input before starting any measurement.
fn nested_source(head : BytesView, tail : BytesView, count : Int32) -> Bytes {
  let output = @buffer.Buffer()
  for _ in 0..<count {
    output.write_bytesview(head)
  }
  output.write_bytesview(b"a")
  for _ in 0..<count {
    output.write_bytesview(tail)
  }
  output.write_bytesview(b";")
  output.to_bytes()
}

///|
/// Consume the actual empty tree, budget diagnostics, source and partial token table.
fn failure_checksum(result : @ts.ParseResult) -> UInt64 {
  if !result.has_errors() || result.tree.node_count() != 1 {
    abort("expected a bounded parse failure")
  }
  try! result.tree.validate()
  let mut hash = @frontend.bytes_checksum(result.source().bytes())
  hash = hash ^ (try! result.tree.kind(result.tree.root())).id().to_uint64()
  let root_span = try! result.tree.span(result.tree.root())
  hash = hash ^ root_span.end.to_uint64()
  for diagnostic in result.diagnostics() {
    if !(diagnostic.code is (WorkBudgetExceeded | NodeBudgetExceeded)) {
      abort("unexpected syntax or AST failure in budget fixture")
    }
    if result.source().slice(diagnostic.span) is None {
      abort("budget diagnostic is outside its owning source")
    }
    hash = (hash ^ diagnostic.code.id().to_uint64()) * 0x100000001b3UL
    hash = (hash ^ diagnostic.span.start.to_uint64()) * 0x100000001b3UL
    hash = (hash ^ diagnostic.span.end.to_uint64()) * 0x100000001b3UL
  }
  hash = hash ^ result.tokens().length().to_uint64()
  for token in result.tokens() {
    hash = (hash ^ token.kind.id().to_uint64()) * 0x100000001b3UL
    hash = (hash ^ token.flags.to_uint64()) * 0x100000001b3UL
    hash = (hash ^ token.span.start.to_uint64()) * 0x100000001b3UL
    hash = (hash ^ token.span.end.to_uint64()) * 0x100000001b3UL
  }
  hash
}

///|
fn main raise {
  let reverse = match @env.args()[1:] {
    [] => false
    ["reverse"] => true
    _ => abort("expression_limits_main [reverse]")
  }
  let member_buffer = @buffer.Buffer()
  member_buffer.write_bytesview(b"a")
  for _ in 0..<2048 {
    member_buffer.write_bytesview(b".b")
  }
  member_buffer.write_bytesview(b";")
  let members = member_buffer.to_bytes()
  let cases : Array[(String, Bytes, Int32, Int32, Int32, @ts.Code)] = [
    (
      "parens-depth",
      nested_source(b"(", b")", 512),
      16,
      8192,
      100000,
      WorkBudgetExceeded,
    ),
    (
      "new-depth",
      nested_source(b"new ", b"", 512),
      16,
      8192,
      100000,
      WorkBudgetExceeded,
    ),
    (
      "template-depth",
      nested_source(b"tag`x${", b"}`", 512),
      16,
      8192,
      100000,
      WorkBudgetExceeded,
    ),
    ("members-nodes", members, 16, 64, 100000, NodeBudgetExceeded),
    (
      "members-work",
      members,
      16,
      8192,
      members.length() + 1,
      WorkBudgetExceeded,
    ),
  ]
  let records : Array[Json] = []
  for (name, bytes, depth, nodes, work, expected_code) in cases {
    let source = @ts.SourceText(
      bytes,
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    for tokens in (if reverse { [true, false] } else { [false, true] }) {
      let parse = () => {
        @ts.parse(
          source,
          lang=JavaScript,
          tokens~,
          max_depth=depth,
          max_nodes=nodes,
          max_work=work,
        )
      }
      let baseline = parse()
      assert_eq(baseline.tree.node_count(), 1)
      assert_eq(baseline.diagnostics().length(), 1)
      assert_eq(baseline.diagnostics()[0].code, expected_code)
      let expected_checksum = failure_checksum(baseline)
      let core = @support.measure(
        "parse-core",
        parse,
        failure_checksum,
        samples=100,
      ).unwrap()
      let complete = @support.measure(
        "parse-consume-release",
        () => failure_checksum(parse()),
        value => value,
        samples=100,
      ).unwrap()
      records.push({
        "fixture": name,
        "source_utf8": @utf8.decode(bytes),
        "source_bytes": bytes.length(),
        "input_checksum": @frontend.bytes_checksum(bytes).to_string(),
        "tokens": tokens,
        "max_depth": depth,
        "max_nodes": nodes,
        "max_work": work,
        "nodes": baseline.tree.node_count(),
        "diagnostics": baseline.diagnostics(),
        "retained_tokens": baseline.tokens().length(),
        "result_checksum": expected_checksum.to_string(),
        "measurements": [core, complete],
      })
    }
  }
  let report : Json = {
    "task": "P2-01.09",
    "backend": "native",
    "reverse_tokens": reverse,
    "raw_samples": 2000,
    "records": records,
    "boundary": "Source construction precedes timing. Core retains the actual failed ParseResult after the clock stops; complete consumes the empty tree, structured budget diagnostic, source bytes and partial tokens, then releases the result. Each fixture is syntactically valid and stops at the explicit node/work/depth limit. Defaults and full compiler lifecycle remain later gate work.",
  }
  println(report.stringify())
}
