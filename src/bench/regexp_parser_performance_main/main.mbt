///|
fn fixture(family : String, count : Int32) -> @ts.SourceText raise {
  assert_true(count > 0 && count <= 16384)
  let text = StringBuilder()
  text.write_string("/*π😀 literal parser native corpus*/\n")
  for i in 0..<count {
    match family {
      "valid" => {
        text.write_string("let r\{i}a=/(?<n>a|[b-d])+\\k<n>(?i-m:a){1,3}?/;\n")
        text.write_string(
          "let r\{i}b=/(?<n>\\p{Script=Tai_Yo}|😀)\\k<n>/u;\n",
        )
        text.write_string("let r\{i}c=/[[\\q{a|b}]&&\\p{ASCII}]/v;\n")
      }
      "mixed" =>
        text.write_string(
          "function f\{i}(x=/a/u){return ()=>/a{2}/;}class C\{i}{f=/[[a]--[b]]/v;m(x=/\\p{L}/u){return `${/a/.source}`;}}\n",
        )
      "invalid" => text.write_string("let r\{i}=/a{2,1}/u;\n")
      "limited" => {
        text.write_string("let r\{i}=/")
        for _ in 0..<64 {
          text.write_string("(")
        }
        text.write_string("a")
        for _ in 0..<64 {
          text.write_string(")")
        }
        text.write_string("/v;\n")
      }
      _ => fail("unknown literal parser family")
    }
  }
  @ts.SourceText(
    @utf8.encode(text.to_string()),
    file_id=@ts.FileId::from_index(42).unwrap(),
    generation=@ts.Generation::from_raw(73UL),
  )
}

///|
fn parse(
  source : @ts.SourceText,
  family : String,
  collect : Bool,
) -> @ts.ParseResult {
  @ts.parse(
    source,
    lang=JavaScript,
    comments=if collect { Collect } else { Skip },
    tokens=collect,
    preserve_parens=collect,
    max_work=50000000,
    max_depth=if family == "limited" { 8 } else { 128 },
  )
}

///|
fn observe(
  result : @ts.ParseResult,
  family : String,
  count : Int32,
) -> UInt64 raise {
  assert_eq(result.source().file_id().raw(), 42U)
  assert_eq(result.source().generation().raw(), 73UL)
  assert_eq(result.lang, JavaScript)
  assert_eq(result.source_type, Module)
  if family is ("valid" | "mixed") {
    return @frontend.checksum(result) + tables(result)
  }
  assert_true(result.has_errors())
  result.tree.validate()
  let mut sum = result.source().length().to_uint64() +
    result.tree.reserved_payload_bytes()
  if family == "limited" {
    assert_eq(result.tree.node_count(), 1)
    assert_eq(result.diagnostics().length(), 1)
    assert_eq(result.diagnostics()[0].code, WorkBudgetExceeded)
    assert_eq(result.diagnostics()[0].parameters()[0], Number(14))
    guard result.tree.data(result.tree.root()) is Program(body, lang, goal) else {
      fail("resource stop must publish Program")
    }
    assert_eq(body.length(), 0)
    assert_eq(lang, result.lang)
    assert_eq(goal, result.source_type)
    let span = result.tree.span(result.tree.root())
    sum += body.start().to_uint64() +
      body.length().to_uint64() +
      span.start.to_uint64() +
      span.end.to_uint64() +
      result.tree.flags(result.tree.root()).to_uint64()
  } else {
    assert_eq(result.diagnostics().length(), count)
    let pending = [result.tree.root()]
    let mut literals = 0
    for ;; {
      guard pending.pop() is Some(id) else { break }
      let span = result.tree.span(id)
      sum += result.tree.kind(id).id().to_uint64() +
        result.tree.flags(id).to_uint64() +
        span.start.to_uint64() +
        span.end.to_uint64()
      match result.tree.data(id) {
        RegExpLiteral(pattern, flags) => {
          assert_eq(flags, 32U)
          assert_eq(result.tree.flags(id) & @ast.RECOVERED, @ast.RECOVERED)
          assert_eq(result.source().slice(pattern).unwrap(), b"a{2,1}"[:])
          sum += pattern.start.to_uint64() +
            pattern.end.to_uint64() +
            flags.to_uint64() +
            @frontend.bytes_checksum(result.tree.raw_text(id))
          literals += 1
        }
        Identifier(_) => {
          sum += result.tree.identifier_role(id).id().to_uint64()
          for byte in result.tree.raw_text(id) {
            sum += byte.to_uint64()
          }
        }
        Program(body, lang, goal) => {
          assert_eq(lang, result.lang)
          assert_eq(goal, result.source_type)
          sum += body.start().to_uint64() + body.length().to_uint64()
        }
        VariableStatement(kind, declarations) =>
          sum += kind.id().to_uint64() +
            declarations.start().to_uint64() +
            declarations.length().to_uint64()
        VariableDeclarator(binding, value) => {
          sum += binding.raw().to_uint64()
          if value is Some(child) {
            sum += child.raw().to_uint64()
          }
        }
        _ => fail("unexpected recovered corpus payload")
      }
      for child in 0..<result.tree.child_count(id) {
        sum += result.tree.child_at(id, child).raw().to_uint64()
        pending.push(
          result.tree.child_at(id, result.tree.child_count(id) - child - 1),
        )
      }
    }
    assert_eq(literals, count)
    for issue in result.diagnostics() {
      assert_eq(issue.code, InvalidRegExpPattern)
      assert_eq(issue.parameters()[0], Number(10))
    }
  }
  sum + tables(result)
}

///|
fn tables(result : @ts.ParseResult) -> UInt64 {
  let mut sum = result.comments().length().to_uint64() +
    result.tokens().length().to_uint64() +
    result.diagnostics().length().to_uint64()
  for issue in result.diagnostics() {
    ignore(result.source().slice(issue.span).unwrap())
    sum += issue.code.id().to_uint64() +
      issue.span.start.to_uint64() +
      issue.span.end.to_uint64()
    for parameter in issue.parameters() {
      sum += match parameter {
        Number(value) => value.to_uint64()
        Text(value) => @frontend.bytes_checksum(@utf8.encode(value))
      }
    }
  }
  for token in result.tokens() {
    sum += token.kind.id().to_uint64() +
      token.flags.to_uint64() +
      token.span.start.to_uint64() +
      token.span.end.to_uint64()
  }
  for comment in result.comments() {
    sum += comment.span.start.to_uint64() +
      comment.span.end.to_uint64() +
      (match comment.kind {
        Line => 1UL
        Block => 2UL
        Hashbang => 3UL
      })
    for byte in result.source().slice(comment.span).unwrap() {
      sum += byte.to_uint64()
    }
  }
  sum
}

///|
fn timing(
  family : String,
  count : Int32,
  collect : Bool,
  samples : Int32,
) -> Json raise {
  let source = fixture(family, count)
  let (expected, nodes, issues) = {
    let baseline = parse(source, family, collect)
    (
      observe(baseline, family, count),
      baseline.tree.node_count(),
      baseline.diagnostics().length(),
    )
  }
  let measurements : Array[@support.Measurement] = [
    @support.measure(
      "parser-core",
      () => parse(source, family, collect),
      result => try! observe(result, family, count),
      warmups=20,
      samples~,
    ).unwrap(),
    @support.measure(
      "parser-consume-release",
      () => try! observe(parse(source, family, collect), family, count),
      value => {
        try! assert_eq(value, expected)
        value
      },
      warmups=20,
      samples~,
    ).unwrap(),
    @support.measure(
      "parser-batch-10",
      () => {
        let mut sum = 0UL
        for _ in 0..<10 {
          sum += try! observe(parse(source, family, collect), family, count)
        }
        sum
      },
      value => {
        try! assert_eq(value, expected * 10UL)
        value
      },
      warmups=20,
      samples~,
    ).unwrap(),
  ]
  if family is ("valid" | "mixed") {
    let baseline = parse(source, family, collect)
    let output = @ts.print(baseline.tree, comments=baseline.comments())
    measurements.push(
      @support.measure(
        "print-core",
        () => try! @ts.print(baseline.tree, comments=baseline.comments()),
        bytes => {
          try! assert_eq(bytes, output)
          @frontend.bytes_checksum(bytes)
        },
        warmups=20,
        samples~,
      ).unwrap(),
    )
  }
  {
    "task": "P2-06.07",
    "backend": "native",
    "family": family,
    "count": count,
    "collector": collect,
    "source_bytes": source.length(),
    "input_checksum": @frontend.bytes_checksum(source.bytes().to_owned()).to_string(),
    "nodes": nodes,
    "diagnostics": issues,
    "measurements": measurements,
    "boundary": "All three literal modes, mixed function/class/template contexts, recovered pattern errors and finite depth stops use actual native parser results. Fixture/source/calibration outside timing; core returns owning ParseResult, complete consumes full metadata and releases, batch repeats ten, print only valid trees. Allocator/live-object/CPU/cross-system assertions require separate evidence.",
  }
}

///|
async fn command(byte : Byte) -> Unit {
  assert_eq(@stdio.stdin.read_exactly(1)[0], byte)
}

///|
fn collector(profile : String) -> Bool raise {
  match profile {
    "on" => true
    "off" => false
    _ => fail("collector must be on or off")
  }
}

///|
async fn memory(
  family : String,
  count : Int32,
  collect : Bool,
  retained_count : Int32,
) -> Unit {
  assert_true(retained_count > 0 && retained_count <= 65536)
  let source = fixture(family, count)
  let results : Array[@ts.ParseResult] = []
  @stdio.stdout.write("ready\n")
  command(b'b')
  let mut sum = 0UL
  let mut nodes = 0UL
  let mut diagnostics = 0UL
  let mut reserved_payload = 0UL
  for _ in 0..<retained_count {
    let result = parse(source, family, collect)
    sum += observe(result, family, count)
    nodes += result.tree.node_count().to_uint64()
    diagnostics += result.diagnostics().length().to_uint64()
    reserved_payload += result.tree.reserved_payload_bytes()
    results.push(result)
  }
  @stdio.stdout.write(
    "built " +
    (
      {
        "source_bytes": source.length(),
        "retained_count": results.length(),
        "checksum": sum.to_string(),
        "nodes": nodes.to_string(),
        "diagnostics": diagnostics.to_string(),
        "reserved_ast_payload_bytes": reserved_payload.to_string(),
      } : Json).stringify() +
    "\n",
  )
  command(b'r')
  results.clear()
  assert_eq(results.length(), 0)
  @stdio.stdout.write("released\n")
  command(b'q')
  let final_check = observe(parse(source, family, collect), family, count)
  assert_eq(final_check * retained_count.to_uint64(), sum)
}

///|
async fn main {
  match @env.args()[1:] {
    ["fixture", family, count] => {
      let source = fixture(family, @string.parse_int(count))
      println(
        (
          {
            "family": family,
            "source": @utf8.decode(source.bytes().to_owned()),
          } : Json).stringify(),
      )
    }
    ["time", family, count, profile, samples] =>
      println(
        timing(
          family,
          @string.parse_int(count),
          collector(profile),
          @string.parse_int(samples),
        ).stringify(),
      )
    ["memory", family, count, profile, retained] =>
      memory(
        family,
        @string.parse_int(count),
        collector(profile),
        @string.parse_int(retained),
      )
    _ =>
      abort(
        "regexp_parser_performance_main fixture <family> <count> | time <family> <count> <on|off> <samples> | memory <family> <count> <on|off> <retained>",
      )
  }
}
