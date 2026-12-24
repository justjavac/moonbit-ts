///|
/// Keep function/object/let-bracket prefixes from being parsed as declarations.
fn Printer::statement_needs_grouping(
  self : Printer,
  id : @ast.NodeId,
  functions~ : Bool = true,
) -> Bool raise @ast.AstError {
  let mut in_postfix = false
  for current = id {
    match self.tree.data(current) {
      FunctionExpression(_, _, _, _, _) => break functions
      ClassExpression(_, _, _) | TypedClassExpression(_, _, _, _, _) =>
        break functions
      ObjectExpression(_) | ObjectPattern(_) => break !in_postfix
      BinaryExpression(left, _, _)
      | LogicalExpression(left, _, _)
      | AsExpression(left, _)
      | SatisfiesExpression(left, _)
      | AssignmentExpression(left, _, _) => {
        if in_postfix {
          break false
        }
        continue left
      }
      MemberExpression(object_node, _, computed, optional) => {
        if computed &&
          !optional &&
          self.tree.kind(object_node) == Identifier &&
          self.tree.raw_text(object_node) == b"let" {
          break true
        }
        in_postfix = true
        continue object_node
      }
      CallExpression(callee, _, _) | TaggedTemplateExpression(callee, _) => {
        in_postfix = true
        continue callee
      }
      NonNullExpression(operand) | InstantiationExpression(operand, _) => {
        in_postfix = true
        continue operand
      }
      ChainExpression(inner) => {
        if in_postfix {
          break false
        }
        continue inner
      }
      SequenceExpression(expressions) => {
        if in_postfix {
          break false
        }
        continue self.tree.list_at(expressions, 0)
      }
      ConditionalExpression(condition, _, _) => {
        if in_postfix {
          break false
        }
        continue condition
      }
      UpdateExpression(argument, _, false) => continue argument
      _ => break false
    }
  }
}
