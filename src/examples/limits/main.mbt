///|
fn main raise {
  let source = @ts.SourceText(
    b"f(a,tag`x${[b,c]}`);",
    file_id=@ts.FileId::from_index(0).unwrap(),
  )
  let limited = @ts.parse(
    source,
    lang=JavaScript,
    source_type=Script,
    max_scratch=3,
  )
  assert_true(limited.has_errors())
  assert_eq(limited.diagnostics()[0].code.id(), 2003U)
  assert_eq(limited.tree.node_count(), 1)
  let complete = @ts.parse(
    source,
    lang=JavaScript,
    source_type=Script,
    max_scratch=4,
  )
  assert_false(complete.has_errors())
  complete.tree.validate()
  let regexp_source = source.revise(b"f(a,/(?<n>x)/);").unwrap()
  let regexp_stop = @ts.parse(
    regexp_source,
    lang=JavaScript,
    source_type=Script,
    max_scratch=8,
  )
  assert_true(regexp_stop.has_errors())
  assert_eq(regexp_stop.diagnostics()[0].code.id(), 2003U)
  assert_eq(complete.source().bytes(), source.bytes())
  println(
    "native scratch: nested limit 3 -> MBTS2003, limit 4 -> \{complete.tree.node_count()} nodes; regexp shares remainder; old source retained",
  )
}
