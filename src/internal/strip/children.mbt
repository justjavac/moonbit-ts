///|
/// Append semantic children in child_at order, grouping common fixed shapes to
/// avoid per-index child_at_data projections on hot traversals.
fn push_children(
  tree : @ast.Tree,
  id : @ast.NodeId,
  data : @ast.NodeData,
  out : Array[@ast.NodeId],
) -> Unit raise @ast.AstError {
  match data {
    Identifier(_)
    | NumericLiteral(_)
    | StringLiteral(_)
    | BigIntLiteral(_)
    | RegExpLiteral(_, _)
    | PrivateIdentifier(_)
    | BooleanLiteral(_)
    | NullLiteral
    | ThisExpression
    | SuperExpression
    | ArrayHole
    | KeywordType(_)
    | TemplateElement(_, _, _)
    | EmptyStatement
    | ErrorNode
    | DebuggerStatement
    | JsxText
    | JsxString => ()
    Program(range, _, _)
    | Block(range)
    | ClassBody(range)
    | StaticBlock(range)
    | NamespaceBody(range)
    | VariableStatement(_, range)
    | SequenceExpression(range)
    | ArrayExpression(range)
    | ObjectExpression(range)
    | ArrayPattern(range)
    | UnionType(range)
    | IntersectionType(range)
    | TupleType(range)
    | TypeLiteral(range)
    | ObjectPattern(range) =>
      for i in 0..<range.length() {
        out.push(tree.list_at(range, i))
      }
    BinaryExpression(left, right, _)
    | AssignmentExpression(left, right, _)
    | LogicalExpression(left, right, _)
    | MemberExpression(left, right, _, _)
    | ObjectProperty(left, right, _, _, _, _)
    | MethodDefinition(left, right, _, _, _)
    | TypedMethodDefinition(left, right, _, _, _)
    | PatternProperty(left, right, _, _)
    | AssignmentPattern(left, right)
    | AsExpression(left, right)
    | SatisfiesExpression(left, right)
    | TypeAssertionExpression(right, left)
    | MetaProperty(left, right)
    | WhileStatement(left, right)
    | DoWhileStatement(left, right)
    | WithStatement(left, right)
    | LabeledStatement(left, right)
    | ImportSpecifier(left, right)
    | ImportEqualsDeclaration(left, right)
    | JsxQualifiedName(left, right)
    | ImportAttribute(left, right)
    | ImportTypeAttribute(left, right)
    | ExportSpecifier(left, right)
    | QualifiedTypeName(left, right)
    | IndexedAccessType(left, right) => {
      out.push(left)
      out.push(right)
    }
    ParenthesizedExpression(child)
    | ExpressionStatement(child)
    | UnaryExpression(child, _)
    | AwaitExpression(child)
    | UpdateExpression(child, _, _)
    | ChainExpression(child)
    | NonNullExpression(child)
    | SpreadElement(child)
    | RestElement(child)
    | ThrowStatement(child)
    | LiteralType(child)
    | ParenthesizedType(child)
    | ArrayType(child)
    | TypeOperator(child, _)
    | ExportDefaultDeclaration(child)
    | ExternalModuleReference(child)
    | JsxSpreadAttribute(child)
    | ExportEqualsDeclaration(child)
    | InferType(child)
    | AmbientDeclaration(child)
    | ParameterProperty(child) => out.push(child)
    _ => {
      let count = tree.child_count_data(id, data)
      for i in 0..<count {
        out.push(tree.child_at_data(id, data, i))
      }
    }
  }
}
