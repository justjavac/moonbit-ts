///|
/// Check owning results and every published literal against independent standalone validation.
fn fuzz_result(
  bytes : Bytes,
  index : Int32,
  goal : @ts.SourceType,
  collect : Bool,
  work : Int32,
  depth : Int32,
  nodes : Int32,
) -> UInt64 raise {
  let padded = @buffer.Buffer()
  padded.write_bytesview(b"padding")
  padded.write_bytesview(bytes)
  padded.write_bytesview(b"suffix")
  let input = padded.to_bytes()
  let source = @ts.SourceText(
    input[7:7 + bytes.length()],
    file_id=@ts.FileId::from_index(index).unwrap(),
    generation=@ts.Generation::from_raw(73UL),
  )
  let result = @ts.parse(
    source,
    lang=JavaScript,
    source_type=goal,
    comments=if collect { Collect } else { Skip },
    tokens=collect,
    preserve_parens=collect,
    max_work=work,
    max_depth=depth,
    max_nodes=nodes,
  )
  result.tree.validate()
  assert_eq(result.source().bytes(), bytes[:])
  assert_eq(result.source().generation().raw(), 73UL)
  let mut sum = 0UL
  for issue in result.diagnostics() {
    assert_false(issue.code == InvalidAst)
    ignore(source.slice(issue.span).unwrap())
    sum += issue.code.id().to_uint64() +
      issue.span.start.to_uint64() +
      issue.span.end.to_uint64()
  }
  for index in 0..<result.tree.node_count() {
    let id = @ts.NodeId::from_index(index).unwrap()
    sum += result.tree.kind(id).id().to_uint64()
    if result.tree.data(id) is RegExpLiteral(pattern, flags) {
      let validation = @ts.validate_regexp(
        @ts.RegExpInput(source, pattern, flags~),
        max_work=1000000,
        max_depth=128,
        max_captures=1000000,
      )
      if (result.tree.flags(id) & @ast.RECOVERED) != 0U {
        assert_eq(validation.status(), Invalid)
        let expected = validation.diagnostics()[0]
        assert_true(
          result
          .diagnostics()
          .any(issue => {
            issue.code == InvalidRegExpPattern &&
            issue.span == expected.span &&
            issue.parameters() ==
            [Number(expected.code.id().reinterpret_as_int())]
          }),
        )
      } else {
        assert_eq(validation.status(), Valid)
      }
      sum += validation.work().to_uint64() +
        validation.input().raw().length().to_uint64()
    }
  }
  for token in result.tokens() {
    ignore(source.slice(token.span).unwrap())
    sum += token.kind.id().to_uint64() + token.flags.to_uint64()
  }
  for comment in result.comments() {
    sum += source.slice(comment.span).unwrap().length().to_uint64()
  }
  if !collect {
    assert_eq(result.tokens().length(), 0)
    assert_eq(result.comments().length(), 0)
  }
  let retained = result.diagnostics()
  let revision = source.revise(b"let replacement=1;").unwrap()
  assert_false(
    @ts.parse(revision, lang=JavaScript, source_type=goal).has_errors(),
  )
  assert_eq(revision.generation().raw(), 74UL)
  assert_eq(result.source().bytes(), bytes[:])
  assert_eq(retained.length(), result.diagnostics().length())
  for index, issue in retained {
    let current = result.diagnostics()[index]
    assert_eq(issue.code, current.code)
    assert_eq(issue.span, current.span)
    assert_eq(issue.severity, current.severity)
    assert_eq(issue.parameters(), current.parameters())
  }
  result.tree.validate()
  sum
}

///|
fn mutate(bytes : Bytes, offset : Int32, replacement : Byte?) -> Bytes {
  let buffer = @buffer.Buffer()
  buffer.write_bytesview(bytes[:offset])
  if replacement is Some(byte) {
    buffer.write_byte(byte)
  }
  buffer.write_bytesview(bytes[(offset + 1).min(bytes.length()):])
  buffer.to_bytes()
}

///|
/// Deterministic raw mutations include delimiters, non-UTF8 and finite parser budgets.
fn fuzz() -> Json raise {
  let seeds : Array[String] = [
    "/*π😀*/let r=/(?<n>a)\\k<n>/u;let tail=1;", "let f=(x=/a{2,1}/v)=>x;let tail=1;",
    "async(/[[a]--[b]]/v);let tail=1;", "function f(x=/(?i-m:a)/){return /a/u;}let tail=1;",
    "class C{f=/\\p{L}/u;m(){return /[a-b]/v;}}let tail=1;", "let x=`${/a/.source}${/\\q{a}/v}`;let tail=1;",
    "const x={[/a/]:/a/,m(){return /(?<n>a)\\k<bad>/u;}};let tail=1;", "export const x=import('x',{with:{regex:/a/v}});let tail=1;",
  ]
  let replacements : Array[Byte?] = [
    None,
    Some(b'/'),
    Some(b'\\'),
    Some(b'['),
    Some(b']'),
    Some(b')'),
    Some(b';'),
    Some(b'\xff'),
  ]
  let mut cases = 0
  let mut checksum = 0UL
  let mut mutations = 0
  for seed in seeds {
    let bytes = @utf8.encode(seed)
    let offsets : Map[Int32, Unit] = Map([])
    for step in 0..<=12 {
      offsets.set(step * bytes.length() / 12, ())
    }
    for offset, _ in offsets {
      for replacement in replacements {
        let mutated = mutate(bytes, offset, replacement)
        mutations += 1
        for goal in [@ts.SourceType::Module, Script, CommonJs] {
          for collect in [false, true] {
            for
              (work, depth, nodes) in [
                (0, 128, 256),
                (mutated.length() + 32, 8, 256),
                (1000000, 128, 256),
                (1000000, 128, 1),
              ] {
              let failed = try {
                checksum += fuzz_result(
                  mutated, cases, goal, collect, work, depth, nodes,
                )
                None
              } catch {
                error => Some("\{Repr(error)}")
              }
              guard failed is None else {
                let raw : Array[Int32] = mutated
                  .iter()
                  .map(byte => byte.to_int())
                  .to_array()
                fail(
                  "Literal fuzz reproducer: " +
                  (
                    {
                      "index": cases,
                      "seed": seed,
                      "offset": offset,
                      "source_bytes": raw,
                      "goal": "\{Repr(goal)}",
                      "collector": collect,
                      "work": work,
                      "depth": depth,
                      "nodes": nodes,
                      "failure": failed,
                    } : Json).stringify(),
                )
              }
              cases += 1
            }
          }
        }
      }
    }
  }
  {
    "task": "P2-06.07",
    "backend": "native",
    "seeds": seeds.length(),
    "mutations": mutations,
    "checks": cases,
    "source_goals": 3,
    "collector_profiles": 2,
    "budget_profiles": 4,
    "checksum": checksum.to_string(),
    "boundary": "Eight complete grammar seeds; deterministic removal/replacement at thirteen source positions, delimiters and invalid UTF8. Each owning tree validates; every published literal agrees with standalone validator and recovered cause/span. Tables and retained source survive revision. Four finite work/depth/node profiles; raw subview starts seven bytes into an unrelated buffer. This bounded mutation corpus is separate from universal JS fuzzing and cross-system memory acceptance.",
  }
}
