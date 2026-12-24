///|
fn structural_annotation(
  tree : @ast.Tree,
  statement : Int32,
) -> @ast.NodeId raise {
  let declaration = tree.child_at(tree.child_at(tree.root(), statement), 0)
  match tree.data(declaration) {
    TypedVariableDeclarator(_, annotation, _) => annotation
    _ => fail("missing typed declaration")
  }
}

///|
test "TS tuple children preserve labels, elements, optional markers and rest" {
  let source = input(
    b"let t: [head: string, tail?: number, ...more: boolean[]]; let u: [number?, ...string[]];",
  )
  let parsed = @parser.parse(source, lang=TypeScript)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  let tree = parsed.tree
  tree.validate()
  let tuple = structural_annotation(tree, 0)
  assert_eq(tree.kind(tuple), TupleType)
  assert_eq(tree.child_count(tuple), 3)
  let optional = tree.child_at(tuple, 1)
  let rest = tree.child_at(tuple, 2)
  guard tree.data(optional) is TupleElement(Some(label), annotation) else {
    fail("missing labeled tuple element")
  }
  assert_eq(source.slice(tree.span(label)).unwrap(), b"tail")
  assert_eq(tree.kind(annotation), KeywordType)
  assert_true((tree.flags(optional) & @ast.TUPLE_OPTIONAL) != 0U)
  assert_true((tree.flags(rest) & @ast.TUPLE_REST) != 0U)
  assert_eq(tree.kind(tree.child_at(rest, 1)), ArrayType)
  let unnamed = tree.child_at(structural_annotation(tree, 1), 0)
  assert_true(tree.data(unnamed) is TupleElement(None, _))
  assert_eq(tree.child_count(unnamed), 1)
}

///|
test "TS structural signatures expose key, type parameters, formals and result in source order" {
  let source = input(
    b"let x: { readonly tag?: 'x'; map<T>(x: T): T; [key: string]: number; [Symbol.iterator](): Iter; new (x: string): Box; (x: number): number; get id(): number; set id(v: number); };",
  )
  let parsed = @parser.parse(source, lang=TypeScript)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  let tree = parsed.tree
  tree.validate()
  let object = structural_annotation(tree, 0)
  assert_eq(tree.kind(object), TypeLiteral)
  let expected : Array[@ast.NodeKind] = [
    PropertySignature,
    MethodSignature,
    IndexSignature,
    MethodSignature,
    ConstructSignature,
    CallSignature,
    GetSignature,
    SetSignature,
  ]
  assert_eq(tree.child_count(object), expected.length())
  for i, kind in expected {
    assert_eq(tree.kind(tree.child_at(object, i)), kind)
  }
  let property = tree.child_at(object, 0)
  assert_eq(
    tree.flags(property) &
    (@ast.TYPE_MEMBER_OPTIONAL | @ast.TYPE_MEMBER_READONLY),
    @ast.TYPE_MEMBER_OPTIONAL | @ast.TYPE_MEMBER_READONLY,
  )
  let signature = tree.child_at(object, 1)
  assert_eq(tree.child_count(signature), 4)
  assert_eq(tree.kind(tree.child_at(signature, 0)), Identifier)
  assert_eq(tree.kind(tree.child_at(signature, 1)), TypeParameter)
  assert_eq(tree.kind(tree.child_at(signature, 2)), TypedParameter)
  assert_eq(tree.kind(tree.child_at(signature, 3)), TypeReference)
  let computed = tree.child_at(object, 3)
  assert_true((tree.flags(computed) & @ast.TYPE_MEMBER_COMPUTED) != 0U)
  assert_eq(tree.kind(tree.child_at(computed, 0)), MemberExpression)
}

///|
test "TS callable type precedence, packed open angles and retained tokens" {
  let source = input(
    b"let packed: Outer<<T>(x: T) => T | null>; let x = a << b; let tuple: ([x: number]); let fn: ({x}: {x: number}) => number;",
  )
  let parsed = @parser.parse(source, lang=TypeScript, tokens=true)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  let tree = parsed.tree
  tree.validate()
  let packed = tree.child_at(structural_annotation(tree, 0), 1)
  assert_eq(tree.kind(packed), FunctionType)
  assert_eq(tree.kind(tree.child_at(packed, 2)), UnionType)
  assert_eq(tree.kind(structural_annotation(tree, 2)), ParenthesizedType)
  assert_eq(tree.kind(structural_annotation(tree, 3)), FunctionType)
  let mut less_than = 0
  let mut shifts = 0
  for token in parsed.tokens() {
    if token.kind == LessThan {
      less_than += 1
      assert_eq(token.span.end - token.span.start, 1)
    } else if token.kind == ShiftLeft {
      shifts += 1
    }
  }
  assert_eq(less_than, 2)
  assert_eq(shifts, 1)
}

///|
test "TS missing structural children retain later declarations and report exact ranges" {
  let cases : Array[(Bytes, @source.Span, @ast.NodeKind)] = [
    (
      b"let broken: [head: , tail: string];\nlet next: number;",
      { start: 19, end: 20, },
      @ast.NodeKind::TupleType,
    ),
    (
      b"let broken: { value: };\nlet next: number;",
      { start: 21, end: 22, },
      @ast.NodeKind::TypeLiteral,
    ),
    (
      b"let broken: () => ;\nlet next: number;",
      { start: 18, end: 19, },
      @ast.NodeKind::FunctionType,
    ),
    (
      b"let broken: { value: number\nlet next: number;",
      { start: 28, end: 31, },
      @ast.NodeKind::TypeLiteral,
    ),
    (
      b"let broken: [number;\nlet next: number;",
      { start: 19, end: 20, },
      @ast.NodeKind::TupleType,
    ),
    (
      b"let broken: (x: string;\nlet next: number;",
      { start: 22, end: 23, },
      @ast.NodeKind::FunctionType,
    ),
  ]
  for (bytes, span, kind) in cases {
    let parsed = @parser.parse(input(bytes), lang=TypeScript, tokens=true)
    let tree = parsed.tree
    tree.validate()
    assert_eq(parsed.diagnostics().length(), 1)
    assert_eq(parsed.diagnostics()[0].span, span)
    assert_eq(tree.child_count(tree.root()), 2)
    let broken = structural_annotation(tree, 0)
    assert_eq(tree.kind(broken), kind)
    assert_true((tree.flags(broken) & @ast.RECOVERED) != 0U)
    assert_eq(tree.kind(structural_annotation(tree, 1)), KeywordType)
  }
}

///|
test "TS structural recursion obeys the parse depth limit" {
  let source = input(b"let x: [[[[[[<T>(x: { y: T }) => T]]]]]];")
  let parsed = @parser.parse(source, lang=TypeScript, max_depth=4)
  assert_true(
    parsed
    .diagnostics()
    .iter()
    .any(diagnostic => diagnostic.code == WorkBudgetExceeded),
  )
  parsed.tree.validate()
}
