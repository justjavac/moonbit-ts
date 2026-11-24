///|
test "import phase and three attribute variants retain stable slots ordered edges and empty clauses" {
  for phase in [@ast.ImportPhase::Evaluate, Source, Defer] {
    for presence in 0..<3 {
      for populated in [false, true] {
        let builder = @ast.Builder(source(b"a 'm' 'v'"))
        let span : @source.Span = { start: 0, end: 9, }
        let source_node = builder.string_literal({ start: 2, end: 5, })
        assert_eq(source_node.raw(), 0U)
        let binding = builder.identifier({ start: 0, end: 1, }, role=Binding)
        let key = builder.identifier({ start: 0, end: 1, }, role=Name)
        let value = builder.string_literal({ start: 6, end: 9, })
        let attribute = builder.import_attribute(key, value, span)
        let specifier = if phase == Defer {
          builder.import_namespace_specifier(binding, span)
        } else {
          builder.import_default_specifier(binding, span)
        }
        let range = builder.list(if populated { [attribute] } else { [] })
        let attributes : @ast.ImportAttributes = match presence {
          0 => Absent
          1 => Present(range)
          _ => LegacyAssert(range)
        }
        let specifiers = builder.list([specifier])
        let declaration = builder.import_declaration(
          specifiers,
          source_node,
          span,
          attributes~,
          phase~,
        )
        let call = builder.import_expression(
          source_node,
          Some(value),
          span,
          phase~,
        )
        let statement = builder.expression_statement(call, span)
        let root = builder.program(
          builder.statement_list([declaration, statement]),
          span,
        )
        let tree = builder.finish(root)
        tree.validate()
        assert_eq(tree.import_phase(declaration), phase)
        assert_eq(tree.import_phase(call), phase)
        assert_eq(attributes.id(), presence.reinterpret_as_uint())
        assert_eq(
          tree.data(declaration),
          @ast.NodeData::ImportDeclaration(specifiers, source_node, attributes),
        )
        assert_eq(tree.child_at(declaration, 0), specifier)
        assert_eq(tree.child_at(declaration, 1), source_node)
        assert_eq(
          tree.child_count(declaration),
          2 + (if presence != 0 && populated { 1 } else { 0 }),
        )
        if presence != 0 && populated {
          assert_eq(tree.child_at(declaration, 2), attribute)
        }
        assert_eq(tree.child_at(call, 0), source_node)
        assert_eq(tree.child_at(call, 1), value)
        assert_eq(tree.child_count(call), 2)
        assert_eq(tree.kind(declaration).id(), 73U)
        assert_eq(tree.kind(call).id(), 39U)
        try tree.import_phase(root) catch {
          @ast.AstError::InvalidPayload => ()
          error => fail("unexpected phase error \{Repr(error)}")
        } noraise {
          _ => fail("non-import phase was accepted")
        }
      }
    }
  }
  println(
    "module-ast variants=18 stable-import-ids=2 ordered-edges-and-presence=18",
  )
}

///|
test "invalid source defer and assert coupled fields reject before appending nodes or extras" {
  let builder = @ast.Builder(source(b"a 'm'"))
  let span : @source.Span = { start: 0, end: 5, }
  let binding = builder.identifier({ start: 0, end: 1, }, role=Binding)
  let module_source = builder.string_literal({ start: 2, end: 5, })
  let default = builder.import_default_specifier(binding, span)
  let star = builder.import_namespace_specifier(binding, span)
  let lists = [
    builder.list([]),
    builder.list([default]),
    builder.list([star]),
    builder.list([default, star]),
  ]
  let invalid_attributes = @ast.ImportAttributes::LegacyAssert(
    builder.list([default]),
  )
  let extras = builder.list([]).start()
  let mut marker = builder.error_node({ start: 0, end: 0, })
  for
    (phase, index) in [
      (@ast.ImportPhase::Source, 0),
      (Source, 2),
      (Source, 3),
      (Defer, 0),
      (Defer, 1),
      (Defer, 3),
    ] {
    try
      builder.import_declaration(lists[index], module_source, span, phase~)
    catch {
      @ast.AstError::InvalidPayload => ()
      error => fail("unexpected phase coupling error \{Repr(error)}")
    } noraise {
      _ => fail("invalid phase clause was accepted")
    }
    let next = builder.error_node({ start: 0, end: 0, })
    assert_eq(next.raw(), marker.raw() + 1U)
    marker = next
    assert_eq(builder.list([]).start(), extras)
  }
  let operations : Array[() -> Unit raise @ast.AstError] = [
    () => {
      ignore(
        builder.import_declaration(
          lists[1],
          module_source,
          span,
          attributes=invalid_attributes,
        ),
      )
    },
    () => {
      ignore(
        builder.export_named_declaration(
          lists[0],
          span,
          attributes=LegacyAssert(lists[0]),
        ),
      )
    },
  ]
  for operation in operations {
    try operation() catch {
      @ast.AstError::InvalidPayload => ()
      error => fail("unexpected assert coupling error \{Repr(error)}")
    } noraise {
      _ => fail("invalid assert coupling was accepted")
    }
    let next = builder.error_node({ start: 0, end: 0, })
    assert_eq(next.raw(), marker.raw() + 1U)
    marker = next
    assert_eq(builder.list([]).start(), extras)
  }
  println("module-builder atomic-invalid-couplings=8")
}
