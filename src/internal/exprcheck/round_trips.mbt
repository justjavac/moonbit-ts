///|
fn same_optional(left : @ast.NodeId?, right : @ast.NodeId?) -> Unit raise {
  assert_eq(left is Some(_), right is Some(_))
}

///|
fn same_semantic_node(
  before : @parser.ParseResult,
  left : @ast.NodeId,
  after : @parser.ParseResult,
  right : @ast.NodeId,
) -> Unit raise {
  let a = before.tree
  let b = after.tree
  assert_eq(a.kind(left), b.kind(right))
  assert_eq(a.flags(left), b.flags(right))
  if a.kind(left) is (ImportDeclaration | ImportExpression) {
    assert_eq(a.import_phase(left), b.import_phase(right))
  }
  match (a.data(left), b.data(right)) {
    (Identifier(_), Identifier(_)) => {
      assert_eq(a.identifier_role(left), b.identifier_role(right))
      assert_eq(a.raw_text(left), b.raw_text(right))
    }
    (NumericLiteral(_), NumericLiteral(_))
    | (StringLiteral(_), StringLiteral(_))
    | (BigIntLiteral(_), BigIntLiteral(_))
    | (PrivateIdentifier(_), PrivateIdentifier(_)) =>
      assert_eq(a.raw_text(left), b.raw_text(right))
    (BooleanLiteral(x), BooleanLiteral(y)) => assert_eq(x, y)
    (RegExpLiteral(x, mask_a), RegExpLiteral(y, mask_b)) => {
      assert_eq(mask_a, mask_b)
      assert_eq(
        before.source().slice(x).unwrap(),
        after.source().slice(y).unwrap(),
      )
      assert_eq(a.raw_text(left), b.raw_text(right))
    }
    (
      TemplateElement(x, role_a, invalid_a),
      TemplateElement(y, role_b, invalid_b),
    ) => {
      assert_eq(role_a, role_b)
      assert_eq(invalid_a, invalid_b)
      assert_eq(
        before.source().slice(x).unwrap(),
        after.source().slice(y).unwrap(),
      )
    }
    (BinaryExpression(_, _, x), BinaryExpression(_, _, y))
    | (LogicalExpression(_, _, x), LogicalExpression(_, _, y))
    | (AssignmentExpression(_, _, x), AssignmentExpression(_, _, y))
    | (UnaryExpression(_, x), UnaryExpression(_, y)) => assert_eq(x, y)
    (UpdateExpression(_, x, prefix_a), UpdateExpression(_, y, prefix_b)) => {
      assert_eq(x, y)
      assert_eq(prefix_a, prefix_b)
    }
    (VariableStatement(x, _), VariableStatement(y, _)) => assert_eq(x, y)
    (
      ObjectProperty(_, _, x, method_a, shorthand_a, computed_a),
      ObjectProperty(_, _, y, method_b, shorthand_b, computed_b),
    ) => {
      assert_eq(x, y)
      assert_eq(method_a, method_b)
      assert_eq(shorthand_a, shorthand_b)
      assert_eq(computed_a, computed_b)
    }
    (
      PatternProperty(_, _, shorthand_a, computed_a),
      PatternProperty(_, _, shorthand_b, computed_b),
    ) => {
      assert_eq(shorthand_a, shorthand_b)
      assert_eq(computed_a, computed_b)
    }
    (CallExpression(_, _, x), CallExpression(_, _, y)) => assert_eq(x, y)
    (
      MemberExpression(_, _, computed_a, optional_a),
      MemberExpression(_, _, computed_b, optional_b),
    ) => {
      assert_eq(computed_a, computed_b)
      assert_eq(optional_a, optional_b)
    }
    (NewExpression(_, _, x), NewExpression(_, _, y)) => assert_eq(x, y)
    (ForOfStatement(_, _, _, x), ForOfStatement(_, _, _, y)) => assert_eq(x, y)
    (
      FunctionDeclaration(name_a, types_a, params_a, return_a, _),
      FunctionDeclaration(name_b, types_b, params_b, return_b, _),
    )
    | (
      FunctionExpression(name_a, types_a, params_a, return_a, _),
      FunctionExpression(name_b, types_b, params_b, return_b, _),
    ) => {
      same_optional(name_a, name_b)
      same_optional(return_a, return_b)
      assert_eq(types_a.length(), types_b.length())
      assert_eq(params_a.length(), params_b.length())
    }
    (
      ArrowFunctionExpression(types_a, params_a, return_a, _, expression_a),
      ArrowFunctionExpression(types_b, params_b, return_b, _, expression_b),
    ) => {
      same_optional(return_a, return_b)
      assert_eq(types_a.length(), types_b.length())
      assert_eq(params_a.length(), params_b.length())
      assert_eq(expression_a, expression_b)
    }
    (ClassDeclaration(name_a, super_a, _), ClassDeclaration(name_b, super_b, _))
    | (ClassExpression(name_a, super_a, _), ClassExpression(name_b, super_b, _)) => {
      same_optional(name_a, name_b)
      same_optional(super_a, super_b)
    }
    (
      PropertyDefinition(_, value_a, computed_a, static_a),
      PropertyDefinition(_, value_b, computed_b, static_b),
    ) => {
      same_optional(value_a, value_b)
      assert_eq(computed_a, computed_b)
      assert_eq(static_a, static_b)
    }
    (
      MethodDefinition(_, _, kind_a, computed_a, static_a),
      MethodDefinition(_, _, kind_b, computed_b, static_b),
    ) => {
      assert_eq(kind_a, kind_b)
      assert_eq(computed_a, computed_b)
      assert_eq(static_a, static_b)
    }
    (YieldExpression(x, delegate_a), YieldExpression(y, delegate_b)) => {
      same_optional(x, y)
      assert_eq(delegate_a, delegate_b)
    }
    (VariableDeclarator(_, x), VariableDeclarator(_, y))
    | (TypedVariableDeclarator(_, _, x), TypedVariableDeclarator(_, _, y))
    | (ReturnStatement(x), ReturnStatement(y))
    | (ImportExpression(_, x), ImportExpression(_, y))
    | (IfStatement(_, _, x), IfStatement(_, _, y))
    | (SwitchCase(x, _), SwitchCase(y, _))
    | (CatchClause(x, _), CatchClause(y, _))
    | (BreakStatement(x), BreakStatement(y))
    | (ContinueStatement(x), ContinueStatement(y)) => same_optional(x, y)
    (
      ForStatement(init_a, condition_a, update_a, _),
      ForStatement(init_b, condition_b, update_b, _),
    ) => {
      same_optional(init_a, init_b)
      same_optional(condition_a, condition_b)
      same_optional(update_a, update_b)
    }
    (TryStatement(_, catch_a, final_a), TryStatement(_, catch_b, final_b)) => {
      same_optional(catch_a, catch_b)
      same_optional(final_a, final_b)
    }
    (Program(_, lang_a, goal_a), Program(_, lang_b, goal_b)) => {
      assert_eq(lang_a, lang_b)
      assert_eq(goal_a, goal_b)
    }
    (ImportDeclaration(_, _, left), ImportDeclaration(_, _, right)) =>
      match (left, right) {
        (Absent, Absent) => ()
        (Present(a), Present(b)) | (LegacyAssert(a), LegacyAssert(b)) =>
          assert_eq(a.length(), b.length())
        _ => fail("import attributes presence changed during printing")
      }
    (ImportDefaultSpecifier(_), ImportDefaultSpecifier(_))
    | (ImportNamespaceSpecifier(_), ImportNamespaceSpecifier(_))
    | (ImportSpecifier(_, _), ImportSpecifier(_, _))
    | (ImportAttribute(_, _), ImportAttribute(_, _)) => ()
    (
      ExportNamedDeclaration(a, x, b, attrs_a),
      ExportNamedDeclaration(c, y, d, attrs_b),
    ) => {
      assert_eq(a is Present(_), c is Present(_))
      assert_eq(b is Present(_), d is Present(_))
      assert_eq(x.length(), y.length())
      match (attrs_a, attrs_b) {
        (Absent, Absent) => ()
        (Present(x), Present(y)) | (LegacyAssert(x), LegacyAssert(y)) =>
          assert_eq(x.length(), y.length())
        _ => fail("export attributes presence changed")
      }
    }
    (ExportAllDeclaration(a, _, attrs_a), ExportAllDeclaration(b, _, attrs_b)) => {
      assert_eq(a is Present(_), b is Present(_))
      match (attrs_a, attrs_b) {
        (Absent, Absent) => ()
        (Present(x), Present(y)) | (LegacyAssert(x), LegacyAssert(y)) =>
          assert_eq(x.length(), y.length())
        _ => fail("star export attributes presence changed")
      }
    }
    (ExportDefaultDeclaration(_), ExportDefaultDeclaration(_))
    | (ExportEqualsDeclaration(_), ExportEqualsDeclaration(_))
    | (ImportEqualsDeclaration(_, _), ImportEqualsDeclaration(_, _))
    | (ExternalModuleReference(_), ExternalModuleReference(_))
    | (QualifiedTypeName(_, _), QualifiedTypeName(_, _))
    | (AsExpression(_, _), AsExpression(_, _))
    | (SatisfiesExpression(_, _), SatisfiesExpression(_, _))
    | (NonNullExpression(_), NonNullExpression(_))
    | (ExportSpecifier(_, _), ExportSpecifier(_, _)) => ()
    (KeywordType(a), KeywordType(b)) => assert_eq(a, b)
    (TypeReference(_, a), TypeReference(_, b)) =>
      assert_eq(a.length(), b.length())
    (TypeParameter(_, a, x), TypeParameter(_, b, y))
    | (TypedParameter(_, a, x), TypedParameter(_, b, y)) => {
      same_optional(a, b)
      same_optional(x, y)
    }
    (JsxElement(_, attrs_a, close_a), JsxElement(_, attrs_b, close_b)) => {
      assert_eq(attrs_a.length(), attrs_b.length())
      same_optional(close_a, close_b)
    }
    (JsxOpening(name_a, attrs_a), JsxOpening(name_b, attrs_b)) => {
      same_optional(name_a, name_b)
      assert_eq(attrs_a.length(), attrs_b.length())
      assert_eq(
        a.jsx_type_arguments(left).map(types => types.length()),
        b.jsx_type_arguments(right).map(types => types.length()),
      )
    }
    (JsxClosing(a), JsxClosing(b))
    | (JsxExpression(a), JsxExpression(b))
    | (JsxAttribute(_, a), JsxAttribute(_, b)) => same_optional(a, b)
    (JsxQualifiedName(_, _), JsxQualifiedName(_, _))
    | (JsxSpreadAttribute(_), JsxSpreadAttribute(_)) => ()
    (JsxText, JsxText) | (JsxString, JsxString) =>
      assert_eq(a.raw_text(left), b.raw_text(right))
    (ParenthesizedExpression(_), ParenthesizedExpression(_))
    | (ExpressionStatement(_), ExpressionStatement(_))
    | (Block(_), Block(_))
    | (ClassBody(_), ClassBody(_))
    | (StaticBlock(_), StaticBlock(_))
    | (EmptyStatement, EmptyStatement)
    | (ErrorNode, ErrorNode)
    | (NullLiteral, NullLiteral)
    | (ThisExpression, ThisExpression)
    | (SuperExpression, SuperExpression)
    | (ConditionalExpression(_, _, _), ConditionalExpression(_, _, _))
    | (SequenceExpression(_), SequenceExpression(_))
    | (ChainExpression(_), ChainExpression(_))
    | (ArrayExpression(_), ArrayExpression(_))
    | (ArrayHole, ArrayHole)
    | (ObjectExpression(_), ObjectExpression(_))
    | (SpreadElement(_), SpreadElement(_))
    | (TemplateLiteral(_, _), TemplateLiteral(_, _))
    | (TaggedTemplateExpression(_, _), TaggedTemplateExpression(_, _))
    | (MetaProperty(_, _), MetaProperty(_, _))
    | (WhileStatement(_, _), WhileStatement(_, _))
    | (DoWhileStatement(_, _), DoWhileStatement(_, _))
    | (ForInStatement(_, _, _), ForInStatement(_, _, _))
    | (SwitchStatement(_, _), SwitchStatement(_, _))
    | (WithStatement(_, _), WithStatement(_, _))
    | (ThrowStatement(_), ThrowStatement(_))
    | (LabeledStatement(_, _), LabeledStatement(_, _))
    | (DebuggerStatement, DebuggerStatement)
    | (ArrayPattern(_), ArrayPattern(_))
    | (ObjectPattern(_), ObjectPattern(_))
    | (RestElement(_), RestElement(_))
    | (AssignmentPattern(_, _), AssignmentPattern(_, _))
    | (AwaitExpression(_), AwaitExpression(_)) => ()
    _ => fail("unregistered semantic round-trip payload: \{Repr(a.kind(left))}")
  }
  assert_eq(a.child_count(left), b.child_count(right))
  for index in 0..<a.child_count(left) {
    same_semantic_node(
      before,
      a.child_at(left, index),
      after,
      b.child_at(right, index),
    )
  }
}

///|
/// Compare every reachable typed field, role, raw value, flag and edge after printing.
///
/// Coordinates and arena IDs change with whitespace. This comparison preserves
/// all syntax payload and list/nullable semantics; its original tree must first
/// pass the independent exact source/AST oracle.
pub fn verify_round_trip(
  before : @parser.ParseResult,
  after : @parser.ParseResult,
) -> Unit raise {
  assert_false(before.has_errors())
  assert_false(after.has_errors())
  before.tree.validate()
  after.tree.validate()
  assert_eq(before.lang, after.lang)
  assert_eq(before.source_type, after.source_type)
  assert_eq(before.resource_management, after.resource_management)
  assert_eq(before.source_phase, after.source_phase)
  assert_eq(before.deferred_imports, after.deferred_imports)
  assert_eq(before.import_assertions, after.import_assertions)
  same_semantic_node(before, before.tree.root(), after, after.tree.root())
  assert_eq(before.comments().length(), after.comments().length())
  for index in 0..<before.comments().length() {
    let a = before.comments()[index]
    let b = after.comments()[index]
    assert_eq(a.kind, b.kind)
    assert_eq(
      before.source().slice(a.span).unwrap(),
      after.source().slice(b.span).unwrap(),
    )
  }
}
