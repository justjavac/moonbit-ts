///|
fn expression_node_kinds(
  tree : @ast.Tree,
  node : @ast.NodeId,
  out : Array[@ast.NodeKind],
) -> Unit raise {
  out.push(tree.kind(node))
  for i in 0..<tree.child_count(node) {
    expression_node_kinds(tree, tree.child_at(node, i), out)
  }
}

///|
test "TS expression printer preserves assertions and relational token boundaries" {
  let source = @source.SourceText(
    @utf8.encode(
      (
        #|const a = x! == y; const b = (f<T>) + y; const c = (x as A) < y;
        #|const d = x < (<T>y); const e = (x satisfies A) | z; const f = f<T> === other;
        #|const g = new C<T>; const h = tag<A<B>>`raw`; const i = f?.<T>(x);
        #|const j = < <T>(x: T) => T> f; const k = f<T> << bits;
        #|(name as T) = source; (<T>box.value) += amount;
        #|for ((slot satisfies T) of items) { (slot as number)++; }
        #|export default a as T;
      ),
    ),
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let parsed = @parser.parse(source, lang=TypeScript, preserve_parens=false)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  parsed.tree.validate()
  let expected : Array[@ast.NodeKind] = []
  expression_node_kinds(parsed.tree, parsed.tree.root(), expected)
  for compact in [false, true] {
    let output = @codegen.print(parsed.tree, compact~)
    let round_trip = @parser.parse(
      source.revise(output).unwrap(),
      lang=TypeScript,
      preserve_parens=false,
    )
    assert_false(
      round_trip.has_errors(),
      msg="\{Repr(round_trip.diagnostics())}",
    )
    round_trip.tree.validate()
    let actual : Array[@ast.NodeKind] = []
    expression_node_kinds(round_trip.tree, round_trip.tree.root(), actual)
    assert_eq(actual, expected)
    assert_eq(@codegen.print(round_trip.tree, compact~), output)
  }
}

///|
test "TS expression printer protects a type at the tail of a nested left operand" {
  let source = @source.SourceText(
    b"const a = (n === (x as T)) | flag; const b = (a + (f<T>)) >> bits; const c = (new F<T>) + value; const d = (! (f<T>)) + value;",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let parsed = @parser.parse(source, lang=TypeScript, preserve_parens=false)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  let expected : Array[@ast.NodeKind] = []
  expression_node_kinds(parsed.tree, parsed.tree.root(), expected)
  for compact in [false, true] {
    let output = @codegen.print(parsed.tree, compact~)
    let round_trip = @parser.parse(
      source.revise(output).unwrap(),
      lang=TypeScript,
      preserve_parens=false,
    )
    assert_false(
      round_trip.has_errors(),
      msg="\{Repr(round_trip.diagnostics())}",
    )
    let actual : Array[@ast.NodeKind] = []
    expression_node_kinds(round_trip.tree, round_trip.tree.root(), actual)
    assert_eq(actual, expected, msg=@utf8.decode(output))
    assert_eq(@codegen.print(round_trip.tree, compact~), output)
  }
}
