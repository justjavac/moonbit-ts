///|
fn expected_roles(
  value : Json,
  role : @ast.IdentifierRole,
  output : Map[String, @ast.IdentifierRole],
) -> Unit raise {
  match value {
    Object(fields) => {
      let kind = match fields.get("type") {
        Some(String(kind)) => kind
        _ => ""
      }
      if kind == "Identifier" {
        guard fields
          is { "start": Number(start, ..), "end": Number(end, ..), .. } else {
          fail("missing model identifier span")
        }
        let key = "\{start}:\{end}"
        assert_false(
          output.contains(key),
          msg="model identifiers must have unique source occurrences",
        )
        output[key] = role
      }
      for key, child in fields {
        let child_role : @ast.IdentifierRole = if (
            kind == "VariableDeclarator" && key == "id"
          ) ||
          (kind == "FunctionDeclaration" && key is ("id" | "params")) ||
          (kind == "CatchClause" && key == "param") {
          Binding
        } else if kind
          is ("LabeledStatement" | "BreakStatement" | "ContinueStatement") &&
          key == "label" {
          Name
        } else {
          Reference
        }
        expected_roles(child, child_role, output)
      }
    }
    Array(values) =>
      for value in values {
        expected_roles(value, role, output)
      }
    _ => ()
  }
}

///|
/// Check grammar-model AST, byte spans, tables and independently inferred roles.
pub fn verify_generated_snapshot(
  result : @parser.ParseResult,
  expected : Json,
) -> Unit raise {
  verify_statement_snapshot(result, expected)
  guard expected is { "program": program, .. } else {
    fail("missing model program")
  }
  let roles : Map[String, @ast.IdentifierRole] = Map([])
  expected_roles(program, Reference, roles)
  for index in 0..<result.tree.node_count() {
    let id = @ast.NodeId::from_index(index).unwrap()
    if result.tree.kind(id) == Identifier {
      let span = result.tree.span(id)
      let key = "\{span.start.to_double()}:\{span.end.to_double()}"
      assert_true(roles.contains(key), msg="unexpected actual identifier")
      assert_eq(result.tree.identifier_role(id), roles[key])
      ignore(roles.remove(key))
    }
  }
  assert_eq(roles.length(), 0, msg="model identifiers must all be present")
}
