///|
/// Carry the last kind lookup out of the wrapper walk.
#valtype
priv struct RuntimeNode {
  id : @ast.NodeId
  kind : @ast.NodeKind
}

///|
/// Follow only wrappers whose runtime expression is their operand.
fn runtime_expression(
  tree : @ast.Tree,
  id : @ast.NodeId,
) -> RuntimeNode raise @ast.AstError {
  for id = id {
    let kind = tree.kind(id)
    if !(kind
      is (ParenthesizedExpression
      | AsExpression
      | SatisfiesExpression
      | TypeAssertionExpression
      | NonNullExpression
      | InstantiationExpression
      | TypedParameter)) {
      return { id, kind, }
    }
    match tree.data(id) {
      ParenthesizedExpression(operand)
      | AsExpression(operand, _)
      | SatisfiesExpression(operand, _)
      | TypeAssertionExpression(operand, _)
      | NonNullExpression(operand)
      | InstantiationExpression(operand, _) => continue operand
      TypedParameter(binding, _, None) if (tree.flags(id) & @ast.PARAMETER_REST) ==
        0U => continue binding
      _ => return { id, kind, }
    }
  }
}

///|
fn is_type_declaration(
  tree : @ast.Tree,
  id : @ast.NodeId,
) -> Bool raise @ast.AstError {
  match tree.kind(id) {
    TypeAliasDeclaration
    | InterfaceDeclaration
    | FunctionSignature
    | AmbientDeclaration => true
    NamespaceDeclaration => type_only_namespace(tree, id)
    _ => false
  }
}

///|
/// Type-only AST children have no counterpart in the JavaScript tree.
fn erased_child(tree : @ast.Tree, id : @ast.NodeId) -> Bool raise @ast.AstError {
  match tree.kind(id) {
    KeywordType
    | TypeReference
    | QualifiedTypeName
    | LiteralType
    | ParenthesizedType
    | ArrayType
    | UnionType
    | IntersectionType
    | TypeOperator
    | TypeParameter
    | TupleType
    | TupleElement
    | TypeLiteral
    | PropertySignature
    | MethodSignature
    | FunctionType
    | ConstructorType
    | CallSignature
    | ConstructSignature
    | IndexSignature
    | GetSignature
    | SetSignature
    | TypeQuery
    | TypePredicate
    | IndexedAccessType
    | ConditionalType
    | InferType
    | MappedType
    | TemplateLiteralType
    | ImportType
    | ImportTypeAttribute
    | TypeAliasDeclaration
    | InterfaceDeclaration
    | FunctionSignature
    | AmbientDeclaration => true
    NamespaceDeclaration => type_only_namespace(tree, id)
    TypedParameter => (tree.flags(id) & @ast.THIS_PARAMETER) != 0U
    TypedPropertyDefinition =>
      (tree.flags(id) & (@ast.CLASS_DECLARE | @ast.CLASS_ABSTRACT)) != 0U
    TypedMethodDefinition => {
      guard tree.data(id) is TypedMethodDefinition(_, function, _, _, _) else {
        raise @ast.AstError::InvalidPayload
      }
      tree.kind(function) == FunctionSignature
    }
    ImportDeclaration
    | ExportAllDeclaration
    | ImportSpecifier
    | ExportSpecifier => module_type_only(tree, id)
    ExportNamedDeclaration | ExportDefaultDeclaration =>
      match tree.data(id) {
        ExportNamedDeclaration(Present(child), _, _, _)
        | ExportDefaultDeclaration(child) => is_type_declaration(tree, child)
        _ => module_type_only(tree, id)
      }
    _ => false
  }
}

///|
fn same_payload(
  original : @ast.Tree,
  left : @ast.NodeId,
  left_data : @ast.NodeData,
  candidate : @ast.Tree,
  right : @ast.NodeId,
  right_data : @ast.NodeData,
) -> Bool raise @ast.AstError {
  match (left_data, right_data) {
    (Program(_, _, a), Program(_, _, b)) => a == b
    (BigIntLiteral(_), BigIntLiteral(_))
    | (PrivateIdentifier(_), PrivateIdentifier(_)) =>
      original.raw_text(left) == candidate.raw_text(right)
    (RegExpLiteral(_, a), RegExpLiteral(_, b)) =>
      a == b && original.raw_text(left) == candidate.raw_text(right)
    (TemplateElement(a, r, invalid_a), TemplateElement(b, s, invalid_b)) =>
      r == s &&
      invalid_a == invalid_b &&
      original.source().slice(a) == candidate.source().slice(b)
    (BooleanLiteral(a), BooleanLiteral(b)) => a == b
    (BinaryExpression(_, _, a), BinaryExpression(_, _, b))
    | (AssignmentExpression(_, _, a), AssignmentExpression(_, _, b))
    | (LogicalExpression(_, _, a), LogicalExpression(_, _, b))
    | (UnaryExpression(_, a), UnaryExpression(_, b)) => a == b
    (UpdateExpression(_, a, prefix_a), UpdateExpression(_, b, prefix_b)) =>
      a == b && prefix_a == prefix_b
    (VariableStatement(a, _), VariableStatement(b, _)) => a == b
    (
      MemberExpression(_, _, computed_a, optional_a),
      MemberExpression(_, _, computed_b, optional_b),
    ) => computed_a == computed_b && optional_a == optional_b
    (
      ObjectProperty(_, _, a, method_a, short_a, computed_a),
      ObjectProperty(_, _, b, method_b, short_b, computed_b),
    ) =>
      a == b &&
      method_a == method_b &&
      short_a == short_b &&
      computed_a == computed_b
    (
      PatternProperty(_, _, short_a, computed_a),
      PatternProperty(_, _, short_b, computed_b),
    ) => short_a == short_b && computed_a == computed_b
    (
      MethodDefinition(_, _, a, computed_a, static_a),
      MethodDefinition(_, _, b, computed_b, static_b),
    ) => a == b && computed_a == computed_b && static_a == static_b
    (
      PropertyDefinition(_, _, computed_a, static_a),
      PropertyDefinition(_, _, computed_b, static_b),
    ) => computed_a == computed_b && static_a == static_b
    (FunctionDeclaration(a, _, _, _, _), FunctionDeclaration(b, _, _, _, _))
    | (FunctionExpression(a, _, _, _, _), FunctionExpression(b, _, _, _, _)) =>
      (a is Some(_)) == (b is Some(_))
    (ForStatement(a, b, c, _), ForStatement(d, e, f, _)) =>
      (a is Some(_)) == (d is Some(_)) &&
      (b is Some(_)) == (e is Some(_)) &&
      (c is Some(_)) == (f is Some(_))
    (ClassDeclaration(a, b, _), ClassDeclaration(c, d, _))
    | (ClassExpression(a, b, _), ClassExpression(c, d, _))
    | (TryStatement(_, a, b), TryStatement(_, c, d)) =>
      (a is Some(_)) == (c is Some(_)) && (b is Some(_)) == (d is Some(_))
    (SwitchCase(a, _), SwitchCase(b, _)) => (a is Some(_)) == (b is Some(_))
    (YieldExpression(_, a), YieldExpression(_, b)) => a == b
    (ImportDeclaration(spec_a, _, attr_a), ImportDeclaration(spec_b, _, attr_b)) =>
      (
        spec_a.length() == spec_b.length() ||
        runtime_specifier_count(original, spec_a) == spec_b.length()
      ) &&
      attr_a.id() == attr_b.id() &&
      original.import_phase(left) == candidate.import_phase(right)
    (ImportExpression(_, _), ImportExpression(_, _)) =>
      original.import_phase(left) == candidate.import_phase(right)
    (
      ExportNamedDeclaration(decl_a, spec_a, source_a, attr_a),
      ExportNamedDeclaration(decl_b, spec_b, source_b, attr_b),
    ) =>
      (decl_a is Present(_)) == (decl_b is Present(_)) &&
      (
        spec_a.length() == spec_b.length() ||
        runtime_specifier_count(original, spec_a) == spec_b.length()
      ) &&
      (source_a is Present(_)) == (source_b is Present(_)) &&
      attr_a.id() == attr_b.id()
    (
      ExportAllDeclaration(exported_a, _, attr_a),
      ExportAllDeclaration(exported_b, _, attr_b),
    ) =>
      (exported_a is Present(_)) == (exported_b is Present(_)) &&
      attr_a.id() == attr_b.id()
    _ => true
  }
}

///|
/// Keep both node IDs inline in the runtime comparison worklist.
#valtype
priv struct RuntimePair {
  original : @ast.NodeId
  candidate : @ast.NodeId
}

///|
/// Compare the runtime projection exactly, without hashing or recursive descent.
pub fn runtime_difference(
  original : @ast.Tree,
  candidate : @ast.Tree,
) -> @source.Span? raise @ast.AstError {
  let pending : Array[RuntimePair] = [
    { original: original.root(), candidate: candidate.root(), },
  ]
  while pending.length() > 0 {
    let last = pending.length() - 1
    let pair = pending.unsafe_get(last)
    pending.truncate(last)
    let { id: left, kind: left_kind, } = runtime_expression(
      original,
      pair.original,
    )
    let { id: right, kind, } = runtime_expression(candidate, pair.candidate)
    // These leaves have neither child ranges nor projected metadata to check.
    if left_kind
      is (Identifier | NumericLiteral | StringLiteral | JsxText | JsxString) {
      if left_kind != kind ||
        (original.flags(left) & (0xffffU ^ @ast.TYPE_ARGUMENTS_PRESENT)) !=
        candidate.flags(right) ||
        (
          left_kind == Identifier &&
          original.identifier_role(left) != candidate.identifier_role(right)
        ) ||
        original.raw_text(left) != candidate.raw_text(right) {
        return Some(original.span(left))
      }
      continue
    }
    let left_data = original.data(left)
    let right_data = candidate.data(right)
    match left_data {
      TypedParameter(_, _, initial) => {
        let expected : @ast.NodeKind = if initial is Some(_) {
          AssignmentPattern
        } else {
          RestElement
        }
        if kind != expected {
          return Some(original.span(left))
        }
      }
      TypedVariableDeclarator(_, _, _) =>
        if kind != VariableDeclarator {
          return Some(original.span(left))
        }
      TypedPropertyDefinition(_, _, value, computed, is_static) =>
        if !(right_data
          is PropertyDefinition(
            _,
            candidate_value,
            candidate_computed,
            candidate_static,
          ) &&
          (value is Some(_)) == (candidate_value is Some(_)) &&
          computed == candidate_computed &&
          is_static == candidate_static) {
          return Some(original.span(left))
        }
      TypedMethodDefinition(_, _, original_kind, computed, is_static) =>
        if !(right_data
          is MethodDefinition(
            _,
            _,
            candidate_kind,
            candidate_computed,
            candidate_static,
          ) &&
          original_kind == candidate_kind &&
          computed == candidate_computed &&
          is_static == candidate_static) {
          return Some(original.span(left))
        }
      TypedClassDeclaration(name, _, heritage, _, _)
      | TypedClassExpression(name, _, heritage, _, _) => {
        let expected : @ast.NodeKind = if left_kind == TypedClassDeclaration {
          ClassDeclaration
        } else {
          ClassExpression
        }
        if kind != expected ||
          !(right_data
          is (ClassDeclaration(candidate_name, candidate_heritage, _)
          | ClassExpression(candidate_name, candidate_heritage, _)) &&
          (name is Some(_)) == (candidate_name is Some(_)) &&
          (heritage is Some(_)) == (candidate_heritage is Some(_))) {
          return Some(original.span(left))
        }
      }
      _ =>
        if left_kind != kind ||
          (original.flags(left) & (0xffffU ^ @ast.TYPE_ARGUMENTS_PRESENT)) !=
          candidate.flags(right) ||
          !same_payload(original, left, left_data, candidate, right, right_data) {
          return Some(original.span(left))
        }
    }
    if (left_data, right_data)
      is (
        Program(left_children, _, _)
        | Block(left_children)
        | VariableStatement(_, left_children),
        Program(right_children, _, _)
        | Block(right_children)
        | VariableStatement(_, right_children),
      ) {
      let mut right_index = 0
      for left_index in 0..<left_children.length() {
        let child = original.list_at(left_children, left_index)
        if erased_child(original, child) {
          continue
        }
        if right_index == right_children.length() {
          return Some(original.span(left))
        }
        pending.push({
          original: child,
          candidate: candidate.list_at(right_children, right_index),
        })
        right_index += 1
      }
      if right_index != right_children.length() {
        return Some(original.span(left))
      }
      continue
    }
    let right_count = candidate.child_count_data(right, right_data)
    let mut right_index = 0
    for left_index in 0..<original.child_count_data(left, left_data) {
      let child = original.child_at_data(left, left_data, left_index)
      if erased_child(original, child) {
        continue
      }
      if right_index == right_count {
        return Some(original.span(left))
      }
      pending.push({
        original: child,
        candidate: candidate.child_at_data(right, right_data, right_index),
      })
      right_index += 1
    }
    if right_index != right_count {
      return Some(original.span(left))
    }
  }
  None
}
