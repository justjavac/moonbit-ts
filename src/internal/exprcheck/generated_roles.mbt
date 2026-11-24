///|
fn expected_roles(
  value : Json,
  role : @ast.IdentifierRole,
  output : Map[String, Array[@ast.IdentifierRole]],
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
        match output.get(key) {
          Some(roles) => roles.push(role)
          None => output[key] = [role]
        }
      }
      for key, child in fields {
        let child_role : @ast.IdentifierRole = if (
            kind == "VariableDeclarator" && key == "id"
          ) ||
          (
            kind
            is ("FunctionDeclaration"
            | "FunctionExpression"
            | "ArrowFunctionExpression") &&
            key is ("id" | "params")
          ) ||
          (kind == "CatchClause" && key == "param") ||
          (kind is ("ClassDeclaration" | "ClassExpression") && key == "id") ||
          (
            kind
            is ("ImportDefaultSpecifier"
            | "ImportNamespaceSpecifier"
            | "ImportSpecifier") &&
            key == "local"
          ) {
          Binding
        } else if (kind == "ArrayPattern" && key == "elements") ||
          (kind == "ObjectPattern" && key == "properties") ||
          (kind == "AssignmentPattern" && key == "left") ||
          (kind == "RestElement" && key == "argument") {
          role
        } else if kind == "Property" && key == "value" {
          role
        } else if kind
          is ("Property" | "MethodDefinition" | "PropertyDefinition") &&
          key == "key" {
          if fields.get("computed") is Some(True) {
            Reference
          } else {
            Name
          }
        } else if kind == "MemberExpression" && key == "property" {
          if fields.get("computed") is Some(True) {
            Reference
          } else {
            Name
          }
        } else if kind == "MetaProperty" && key is ("meta" | "property") {
          Name
        } else if kind == "ExportNamedDeclaration" && key == "specifiers" {
          if fields.get("source") is Some(Null) {
            Reference
          } else {
            Name
          }
        } else if kind == "ExportSpecifier" && key == "local" {
          role
        } else if (
            kind is ("ExportSpecifier" | "ExportAllDeclaration") &&
            key == "exported"
          ) ||
          (kind == "ImportSpecifier" && key == "imported") ||
          (kind == "ImportAttribute" && key == "key") {
          Name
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
  verify_generated_roles(result, expected)
}

///|
/// Compare only independently inferred roles, so role mutation tests are isolated.
pub fn verify_generated_roles(
  result : @parser.ParseResult,
  expected : Json,
) -> Unit raise {
  guard expected is { "program": program, .. } else {
    fail("missing model program")
  }
  let roles : Map[String, Array[@ast.IdentifierRole]] = Map([])
  expected_roles(program, Reference, roles)
  for index in 0..<result.tree.node_count() {
    let id = @ast.NodeId::from_index(index).unwrap()
    if result.tree.kind(id) == Identifier {
      let span = result.tree.span(id)
      let key = "\{span.start.to_double()}:\{span.end.to_double()}"
      assert_true(roles.contains(key), msg="unexpected actual identifier")
      let expected = roles[key]
      let actual = result.tree.identifier_role(id)
      guard expected.search(actual) is Some(index) else {
        fail(
          "identifier role mismatch at \{key}: \{Repr(actual)} vs \{Repr(expected)}",
        )
      }
      ignore(expected.remove(index))
      if expected.is_empty() {
        ignore(roles.remove(key))
      }
    }
  }
  assert_eq(roles.length(), 0, msg="model identifiers must all be present")
}
