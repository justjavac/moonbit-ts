///|
test "native import kinds append stable IDs and distinguish missing from explicit empty attributes" {
  let kinds = [
    @ast.NodeKind::ImportDeclaration,
    ImportDefaultSpecifier,
    ImportNamespaceSpecifier,
    ImportSpecifier,
    ImportAttribute,
  ]
  for index, kind in kinds {
    assert_eq(kind.id(), (73 + index).reinterpret_as_uint())
    assert_eq(@ast.NodeKind::from_id(kind.id()), Some(kind))
    assert_eq(kind.is_statement_list_item(), index == 0)
  }
  assert_eq(
    @ast.NodeKind::from_id(@ast.NODE_KIND_COUNT.reinterpret_as_uint() + 1U),
    None,
  )
  assert_eq(@ast.SCHEMA_VERSION, 34U)
  assert_eq(@ast.NODE_KIND_COUNT, 144)
  for present in [false, true] {
    let source = source(b"'m'")
    let builder = @ast.Builder(source)
    let module_source = builder.string_literal({ start: 0, end: 3, })
    assert_eq(module_source.raw(), 0U)
    let empty = builder.list([])
    let attributes : @ast.ImportAttributes = if present {
      Present(empty)
    } else {
      Absent
    }
    let declaration = builder.import_declaration(
      empty,
      module_source,
      { start: 0, end: 3, },
      attributes~,
    )
    let tree = builder.finish(
      builder.program(builder.statement_list([declaration]), {
        start: 0,
        end: 3,
      }),
    )
    tree.validate()
    assert_eq(
      tree.data(declaration),
      @ast.NodeData::ImportDeclaration(empty, module_source, attributes),
    )
    assert_eq(tree.extras_count(), 6)
    assert_eq(tree.child_count(declaration), 1)
    assert_eq(tree.child_at(declaration, 0), module_source)
    assert_eq(tree.raw_text(module_source), b"'m'")
    try tree.child_at(declaration, 1) catch {
      @ast.AstError::InvalidRange => ()
      error => fail("unexpected import error \{Repr(error)}")
    } noraise {
      _ => fail("out-of-range import child was accepted")
    }
  }
  println("imports-schema kinds=5 absence-checks=2 cold-record-words=5")
}

///|
test "default namespace named and attribute nodes retain direct IDs roles and source-order children" {
  let source = source(b"a b 'm' 'v'")
  let span : @source.Span = { start: 0, end: 11, }
  let builder = @ast.Builder(source)
  let module_source = builder.string_literal({ start: 4, end: 7, })
  let local_a = builder.identifier({ start: 0, end: 1, }, role=Binding)
  let local_b = builder.identifier({ start: 2, end: 3, }, role=Binding)
  let name_a = builder.identifier({ start: 0, end: 1, }, role=Name)
  let quoted_name = builder.string_literal({ start: 8, end: 11, })
  let default = builder.import_default_specifier(local_a, span)
  let namespace_specifier = builder.import_namespace_specifier(local_b, span)
  let named = builder.import_specifier(name_a, local_b, span)
  let string_named = builder.import_specifier(quoted_name, local_a, span)
  let attribute = builder.import_attribute(name_a, quoted_name, span)
  let attributes = @ast.ImportAttributes::Present(builder.list([attribute]))
  let a = builder.import_declaration(
    builder.list([default, namespace_specifier]),
    module_source,
    span,
    attributes~,
  )
  let b = builder.import_declaration(
    builder.list([default, named, string_named]),
    module_source,
    span,
  )
  let root = builder.program(builder.statement_list([a, b]), span)
  let tree = builder.finish(root)
  tree.validate()
  assert_eq(tree.node_count(), 13)
  assert_eq(tree.child_count(a), 4)
  assert_eq(tree.child_count(b), 4)
  for index, child in [default, namespace_specifier, module_source, attribute] {
    assert_eq(tree.child_at(a, index), child)
  }
  for index, child in [default, named, string_named, module_source] {
    assert_eq(tree.child_at(b, index), child)
  }
  assert_eq(tree.child_count(default), 1)
  assert_eq(tree.child_count(namespace_specifier), 1)
  assert_eq(tree.child_count(named), 2)
  assert_eq(tree.child_count(attribute), 2)
  assert_eq(tree.identifier_role(tree.child_at(named, 0)), Name)
  assert_eq(tree.identifier_role(tree.child_at(named, 1)), Binding)
  assert_eq(builder.data(a), tree.data(a))
  println(
    "imports-direct-fields imports=2 specifiers=4 attributes=1 source-zero=1",
  )
}

///|
test "invalid import roles clause order child kinds and capacity reject before changing storage" {
  let source = source(b"a 'm'")
  let span : @source.Span = { start: 0, end: 5, }
  let builder = @ast.Builder(source)
  let reference = builder.identifier({ start: 0, end: 1, })
  let binding = builder.identifier({ start: 0, end: 1, }, role=Binding)
  let name = builder.identifier({ start: 0, end: 1, }, role=Name)
  let module_source = builder.string_literal({ start: 2, end: 5, })
  let default = builder.import_default_specifier(binding, span)
  let namespace_specifier = builder.import_namespace_specifier(binding, span)
  let named = builder.import_specifier(name, binding, span)
  let bad_default = builder.list([named, default])
  let bad_namespace = builder.list([namespace_specifier, named])
  let bad_attributes = @ast.ImportAttributes::Present(builder.list([named]))
  let empty = builder.list([])
  let operations : Array[() -> Unit raise @ast.AstError] = [
    () => ignore(builder.import_default_specifier(reference, span)),
    () => ignore(builder.import_namespace_specifier(name, span)),
    () => ignore(builder.import_specifier(binding, binding, span)),
    () => ignore(builder.import_attribute(name, reference, span)),
    () => ignore(builder.import_declaration(bad_default, module_source, span)),
    () => ignore(builder.import_declaration(bad_namespace, module_source, span)),
    () => {
      ignore(
        builder.import_declaration(
          empty,
          module_source,
          span,
          attributes=bad_attributes,
        ),
      )
    },
    () => ignore(builder.import_declaration(empty, reference, span)),
  ]
  let mut marker = builder.error_node({ start: 0, end: 0, })
  for operation in operations {
    try operation() catch {
      @ast.AstError::InvalidPayload => ()
      error => fail("unexpected import builder error \{Repr(error)}")
    } noraise {
      _ => fail("invalid import payload accepted")
    }
    let next = builder.error_node({ start: 0, end: 0, })
    assert_eq(next.raw(), marker.raw() + 1U)
    marker = next
  }
  let tree = builder.finish(builder.program(builder.statement_list([]), span))
  tree.validate()
  assert_eq(tree.extras_count(), 5)
  let bounded = @ast.Builder(source, max_extras=4)
  let string = bounded.string_literal({ start: 2, end: 5, })
  let empty = bounded.list([])
  try bounded.import_declaration(empty, string, span) catch {
    @ast.AstError::CapacityLimit => ()
    error => fail("unexpected import budget error \{Repr(error)}")
  } noraise {
    _ => fail("five-word record crossed extras budget")
  }
  let next = bounded.empty_statement(span)
  assert_eq(next.raw(), 1U)
  let tree = bounded.finish(bounded.program(bounded.statement_list([]), span))
  tree.validate()
  assert_eq(tree.extras_count(), 0)
  println("imports-builder atomic-rejections=9")
}
