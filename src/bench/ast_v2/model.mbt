///|
/// Build the fixed v2 stress graph of the 41 original physical kinds.
pub fn build(
  groups : Int32,
  nodes : Int32,
  extras : Int32,
) -> @ast.Tree raise @ast.AstError {
  let source = @source.SourceText(
    b"a b #p true false null 1n /x/g `q${a}r` `` \"s\" 1",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let span : @source.Span = { start: 0, end: source.length(), }
  let builder = @ast.Builder(
    source,
    node_capacity=nodes,
    extras_capacity=extras,
  )
  let body : Array[@ast.NodeId] = Array(capacity=groups)
  for _ in 0..<groups {
    let a = builder.identifier({ start: 0, end: 1, })
    let b = builder.identifier({ start: 2, end: 3, }, role=Binding)
    let number = builder.number({ start: 47, end: 48, })
    let string = builder.string_literal({ start: 43, end: 46, })
    let binary = builder.binary(a, number, Add, span)
    let assigned = builder.assignment(b, binary, span)
    let grouped = builder.parenthesized(binary, span)
    let declaration = builder.declarator(b, Some(number), span)
    let variables = builder.variables(Const, builder.list([declaration]), span)
    let statement = builder.expression_statement(assigned, span)
    let returned = builder.return_statement(Some(grouped), span)
    let empty_statement = builder.empty_statement({ start: 1, end: 2, })
    ignore(builder.error_node({ start: 0, end: 0, }))
    let block = builder.block(
      builder.list([variables, statement, returned, empty_statement]),
      span,
    )
    let function = builder.function_declaration(
      Some(a),
      builder.list([b]),
      block,
      span,
    )
    ignore(builder.call(a, builder.list([number, string]), span))
    let private = builder.private_identifier({ start: 4, end: 6, })
    let yes = builder.boolean_literal(true, { start: 7, end: 11, })
    ignore(builder.null_literal({ start: 18, end: 22, }))
    ignore(builder.bigint_literal({ start: 23, end: 25, }))
    ignore(
      builder.regexp_literal({ start: 27, end: 28, }, 2U, {
        start: 26,
        end: 30,
      }),
    )
    ignore(builder.this_expression(span))
    ignore(builder.super_expression(span))
    let unary = builder.unary(a, Negate, span)
    ignore(builder.update(a, Increment, span))
    ignore(builder.logical(a, b, LogicalAnd, span))
    ignore(builder.conditional(yes, a, b, span))
    ignore(builder.sequence(builder.list([a, b]), span))
    let link = builder.member_access(a, private, span, optional=true)
    ignore(builder.new_expression(a, builder.list([b]), span))
    ignore(builder.chain(link, span))
    let hole = builder.array_hole({ start: 11, end: 11, })
    let spread = builder.spread(b, span)
    ignore(builder.array_expression(builder.list([hole, unary, spread]), span))
    let property = builder.property(a, number, span, computed=true)
    let object_value = builder.object_expression(
      builder.list([property, spread]),
      span,
    )
    let head = builder.template_element({ start: 32, end: 33, }, Head, {
      start: 31,
      end: 35,
    })
    let tail = builder.template_element({ start: 37, end: 38, }, Tail, {
      start: 36,
      end: 39,
    })
    let template = builder.template_literal(
      builder.list([head, tail]),
      builder.list([a]),
      { start: 31, end: 39, },
    )
    ignore(builder.tagged_template(a, template, span))
    ignore(builder.import_expression(string, Some(object_value), span))
    ignore(builder.meta_property(a, b, span))
    body.push(function)
  }
  let root = builder.program(builder.list(body), span)
  builder.finish(root)
}

///|
/// Read every actual kind, flag, byte span, typed projection and semantic child.
pub fn fingerprint(tree : @ast.Tree) -> UInt64 {
  let mut hash = 14695981039346656037UL
  for index in 0..<tree.node_count() {
    let id = @ast.NodeId::from_index(index).unwrap()
    let kind = try! tree.kind(id)
    let span = try! tree.span(id)
    let data = try! tree.data(id)
    let payload : UInt64 = match data {
      ExportNamedDeclaration(declaration, specifiers, source, attributes) =>
        export_slot(declaration) +
        specifiers.start().to_uint64() * 131UL +
        specifiers.length().to_uint64() * 17161UL +
        export_slot(source) * 2248091UL +
        export_attribute_payload(attributes) * 294499921UL
      ExportAllDeclaration(exported, source, attributes) =>
        export_slot(exported) +
        source.raw().to_uint64() * 131UL +
        export_attribute_payload(attributes) * 17161UL
      ExportDefaultDeclaration(child) => child.raw().to_uint64()
      ExportSpecifier(origin, exported) =>
        origin.raw().to_uint64() + exported.raw().to_uint64() * 131UL
      BooleanLiteral(value) => if value { 1UL } else { 0UL }
      BinaryExpression(_, _, op)
      | LogicalExpression(_, _, op)
      | AssignmentExpression(_, _, op)
      | UnaryExpression(_, op) => op.id().to_uint64()
      UpdateExpression(_, op, prefix) =>
        op.id().to_uint64() * 2UL + (if prefix { 1UL } else { 0UL })
      MemberExpression(_, _, computed, optional) =>
        (if computed { 1UL } else { 0UL }) + (if optional { 2UL } else { 0UL })
      ObjectProperty(_, _, form, is_method, shorthand, computed) =>
        form.id().to_uint64() +
        (if is_method { 4UL } else { 0UL }) +
        (if shorthand { 8UL } else { 0UL }) +
        (if computed { 16UL } else { 0UL })
      TemplateElement(raw, role, invalid) =>
        raw.start.to_uint64() +
        raw.end.to_uint64() * 131UL +
        role.id().to_uint64() * 17161UL +
        (if invalid { 1UL } else { 0UL })
      RegExpLiteral(raw, flags) =>
        raw.start.to_uint64() +
        raw.end.to_uint64() * 131UL +
        flags.to_uint64() * 17161UL
      Identifier(raw) =>
        raw.start.to_uint64() +
        raw.end.to_uint64() * 131UL +
        (try! tree.identifier_role(id)).id().to_uint64() * 17161UL
      NumericLiteral(raw)
      | StringLiteral(raw)
      | BigIntLiteral(raw)
      | PrivateIdentifier(raw) =>
        raw.start.to_uint64() + raw.end.to_uint64() * 131UL
      Program(range, lang, source_type) =>
        range.start().to_uint64() +
        range.length().to_uint64() * 131UL +
        (match lang {
          JavaScript => 0UL
          Jsx => 1UL
          TypeScript => 2UL
          Tsx => 3UL
        }) *
        17161UL +
        (match source_type {
          Module => 0UL
          Script => 1UL
          CommonJs => 2UL
        }) *
        2248091UL
      ImportDeclaration(specifiers, _, attributes) =>
        specifiers.start().to_uint64() +
        specifiers.length().to_uint64() * 131UL +
        (match attributes {
          Absent => 0UL
          Present(entries) | LegacyAssert(entries) =>
            attributes.id().to_uint64() +
            entries.start().to_uint64() * 17161UL +
            entries.length().to_uint64() * 2248091UL
        })
      Block(range)
      | SequenceExpression(range)
      | ArrayExpression(range)
      | ObjectExpression(range) =>
        range.start().to_uint64() + range.length().to_uint64() * 131UL
      VariableStatement(form, range) =>
        form.id().to_uint64() +
        range.start().to_uint64() * 131UL +
        range.length().to_uint64() * 17161UL
      CallExpression(_, range, _) | NewExpression(_, range, _) =>
        range.start().to_uint64() + range.length().to_uint64() * 131UL
      TemplateLiteral(quasis, expressions) =>
        quasis.start().to_uint64() +
        quasis.length().to_uint64() * 131UL +
        expressions.start().to_uint64() * 17161UL +
        expressions.length().to_uint64() * 2248091UL
      FunctionDeclaration(name, types, parameters, return_type, _)
      | FunctionExpression(name, types, parameters, return_type, _) =>
        (if name is Some(_) { 1UL } else { 0UL }) +
        types.start().to_uint64() * 2UL +
        types.length().to_uint64() * 131UL +
        parameters.start().to_uint64() * 17161UL +
        parameters.length().to_uint64() * 2248091UL +
        (if return_type is Some(_) { 294499921UL } else { 0UL })
      _ => 0UL
    }
    hash = (hash ^ payload) * 1099511628211UL
    if kind is (ImportDeclaration | ImportExpression) {
      hash = (hash ^ (try! tree.import_phase(id)).id().to_uint64()) *
        1099511628211UL
    }
    hash = (hash ^ kind.id().to_uint64()) * 1099511628211UL
    hash = (hash ^ (try! tree.flags(id)).to_uint64()) * 1099511628211UL
    hash = (hash ^ span.start.to_uint64()) * 1099511628211UL
    hash = (hash ^ span.end.to_uint64()) * 1099511628211UL
    for child in 0..<(try! tree.child_count(id)) {
      hash = (hash ^ (try! tree.child_at(id, child)).raw().to_uint64()) *
        1099511628211UL
    }
  }
  hash
}

///|
fn export_slot(slot : @ast.NodeSlot) -> UInt64 {
  match slot {
    Absent => 0UL
    Present(id) => id.raw().to_uint64() + 1UL
  }
}

///|
fn export_attribute_payload(attributes : @ast.ImportAttributes) -> UInt64 {
  match attributes {
    Absent => 0UL
    Present(entries) | LegacyAssert(entries) =>
      attributes.id().to_uint64() +
      entries.start().to_uint64() * 131UL +
      entries.length().to_uint64() * 17161UL
  }
}
