///|
test "ordinary expression corpus covers all 50 operators and six verified syntax families" {
  for groups in [1, 3, 16] {
    let source = @ts.SourceText(
      @frontend.expression_corpus(groups).unwrap(),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let result = @ts.parse(source, lang=JavaScript, tokens=true)
    assert_false(result.has_errors())
    result.tree.validate()
    assert_eq(result.tree.node_count(), groups * 744 + 1)
    let operators = Array::make(51, false)
    let kinds : Map[UInt32, Unit] = Map([])
    for index in 0..<result.tree.node_count() {
      let id = @ts.NodeId::from_index(index).unwrap()
      kinds[result.tree.kind(id).id()] = ()
      match result.tree.data(id) {
        BinaryExpression(_, _, operator)
        | LogicalExpression(_, _, operator)
        | AssignmentExpression(_, _, operator)
        | UnaryExpression(_, operator)
        | UpdateExpression(_, operator, _) =>
          operators[operator.id().reinterpret_as_int()] = true
        _ => ()
      }
    }
    for position in 1..<=50 {
      assert_true(operators[position])
    }
    let required : Array[@ts.NodeKind] = [
      BooleanLiteral,
      NullLiteral,
      BigIntLiteral,
      RegExpLiteral,
      ThisExpression,
      MemberExpression,
      CallExpression,
      NewExpression,
      ChainExpression,
      ArrayExpression,
      ArrayHole,
      ObjectExpression,
      ObjectProperty,
      SpreadElement,
      TemplateLiteral,
      TemplateElement,
      TaggedTemplateExpression,
      ImportExpression,
      MetaProperty,
      ConditionalExpression,
      SequenceExpression,
    ]
    for kind in required {
      assert_true(kinds.contains(kind.id()))
    }
    for compact in [false, true] {
      let output = @ts.print(result.tree, comments=result.comments(), compact~)
      let again = @ts.parse(source.revise(output).unwrap(), lang=JavaScript)
      assert_false(again.has_errors())
      assert_eq(again.tree.node_count(), result.tree.node_count())
      assert_eq(
        @ts.print(again.tree, comments=again.comments(), compact~),
        output,
      )
    }
  }
  assert_true(@frontend.expression_corpus(0) is None)
  assert_true(@frontend.expression_corpus(1025) is None)
}
