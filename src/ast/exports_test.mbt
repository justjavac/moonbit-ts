///|
test "export stable IDs inline node slots and explicit empty attributes" {
  let kinds = [
    @ast.NodeKind::ExportNamedDeclaration,
    ExportDefaultDeclaration,
    ExportAllDeclaration,
    ExportSpecifier,
  ]
  for index, kind in kinds {
    assert_eq(kind.id(), (78 + index).reinterpret_as_uint())
    assert_eq(@ast.NodeKind::from_id(kind.id()), Some(kind))
    assert_eq(kind.is_statement_list_item(), index < 3)
  }
  assert_eq(@ast.SCHEMA_VERSION, 34U)
  assert_eq(@ast.NODE_KIND_COUNT, 144)
  assert_eq(
    @ast.NodeKind::from_id(@ast.NODE_KIND_COUNT.reinterpret_as_uint() + 1U),
    None,
  )
  for present in [false, true] {
    let builder = @ast.Builder(source(b"'m'"))
    let literal = builder.string_literal({ start: 0, end: 3, })
    assert_eq(literal.raw(), 0U)
    let empty = builder.list([])
    let attributes : @ast.ImportAttributes = if present {
      Present(empty)
    } else {
      Absent
    }
    let named = builder.export_named_declaration(
      empty,
      { start: 0, end: 3, },
      source=Present(literal),
      attributes~,
    )
    let all = builder.export_all_declaration(
      literal,
      { start: 0, end: 3, },
      attributes~,
    )
    let tree = builder.finish(
      builder.program(builder.statement_list([named, all]), {
        start: 0,
        end: 3,
      }),
    )
    tree.validate()
    assert_eq(
      tree.data(named),
      @ast.NodeData::ExportNamedDeclaration(
        Absent,
        empty,
        Present(literal),
        attributes,
      ),
    )
    assert_eq(
      tree.data(all),
      @ast.NodeData::ExportAllDeclaration(Absent, literal, attributes),
    )
    assert_eq(tree.child_count(named), 1)
    assert_eq(tree.child_count(all), 1)
    assert_eq(tree.child_at(named, 0), literal)
    assert_eq(tree.child_at(all, 0), literal)
    assert_eq(tree.extras_count(), 12)
    assert_false((@ast.NodeSlot::Absent : @ast.NodeSlot) == Present(literal))
  }
  println(
    "exports-schema kinds=4 node-slots=2 attributes-presence=2 shared-records=6/4 source-zero=1",
  )
}

///|
test "export fields source-order edges local roles and default child zero" {
  let builder = @ast.Builder(source(b"ab 'm' 1"))
  let span : @source.Span = { start: 0, end: 8, }
  let literal = builder.string_literal({ start: 3, end: 6, })
  let reference = builder.identifier({ start: 0, end: 1, })
  let name = builder.identifier({ start: 1, end: 2, }, role=Name)
  let imported = builder.identifier({ start: 0, end: 1, }, role=Name)
  let number = builder.number({ start: 7, end: 8, })
  let local_specifier = builder.export_specifier(reference, name, {
    start: 0,
    end: 2,
  })
  let from_specifier = builder.export_specifier(imported, name, {
    start: 0,
    end: 2,
  })
  let attribute = builder.import_attribute(name, literal, span)
  let local_export = builder.export_named_declaration(
    builder.list([local_specifier]),
    span,
  )
  let from = builder.export_named_declaration(
    builder.list([from_specifier]),
    span,
    source=Present(literal),
    attributes=Present(builder.list([attribute])),
  )
  let all = builder.export_all_declaration(
    literal,
    span,
    exported=Present(name),
    attributes=Present(builder.list([attribute])),
  )
  let default = builder.export_default_declaration(number, span)
  let tree = builder.finish(
    builder.program(
      builder.statement_list([local_export, from, all, default]),
      span,
    ),
  )
  tree.validate()
  for
    (id, expected) in [
      (local_export, [local_specifier]),
      (from, [from_specifier, literal, attribute]),
      (all, [name, literal, attribute]),
      (default, [number]),
    ] {
    assert_eq(tree.child_count(id), expected.length())
    for index, child in expected {
      assert_eq(tree.child_at(id, index), child)
    }
    try tree.child_at(id, expected.length()) catch {
      @ast.AstError::InvalidRange => ()
      error => fail("wrong export edge error \{Repr(error)}")
    } noraise {
      _ => fail("export edge overflow accepted")
    }
  }
  assert_eq(tree.identifier_role(tree.child_at(local_specifier, 0)), Reference)
  assert_eq(tree.identifier_role(tree.child_at(from_specifier, 0)), Name)
  assert_eq(tree.identifier_role(tree.child_at(from_specifier, 1)), Name)
  assert_eq(builder.data(from), tree.data(from))
  let zero_builder = @ast.Builder(source(b"1"))
  let zero = zero_builder.number({ start: 0, end: 1, })
  let zero_default = zero_builder.export_default_declaration(zero, {
    start: 0,
    end: 1,
  })
  let zero_tree = zero_builder.finish(
    zero_builder.program(zero_builder.statement_list([zero_default]), {
      start: 0,
      end: 1,
    }),
  )
  zero_tree.validate()
  assert_eq(zero_tree.child_at(zero_default, 0).raw(), 0U)
  println(
    "exports-fields declarations=4 role-checks=3 source-order-checks=8 default-zero=1",
  )
}

///|
test "export coupled fields roles and record budgets reject atomically" {
  let src = source(b"a 'm'")
  let span : @source.Span = { start: 0, end: 5, }
  let builder = @ast.Builder(src)
  let reference = builder.identifier({ start: 0, end: 1, })
  let name = builder.identifier({ start: 0, end: 1, }, role=Name)
  let binding = builder.identifier({ start: 0, end: 1, }, role=Binding)
  let literal = builder.string_literal({ start: 2, end: 5, })
  let empty = builder.list([])
  let reference_specifier = builder.export_specifier(reference, name, span)
  let name_specifier = builder.export_specifier(name, name, span)
  let reference_list = builder.list([reference_specifier])
  let name_list = builder.list([name_specifier])
  let block = builder.block(empty, span)
  let declaration = builder.function_declaration(None, empty, block, span)
  let invalid_attributes = @ast.ImportAttributes::Present(reference_list)
  let operations : Array[() -> Unit raise @ast.AstError] = [
    () => ignore(builder.export_specifier(binding, name, span)),
    () => ignore(builder.export_specifier(name, reference, span)),
    () => {
      ignore(
        builder.export_named_declaration(
          empty,
          span,
          declaration=Present(declaration),
          source=Present(literal),
        ),
      )
    },
    () => {
      ignore(
        builder.export_named_declaration(
          name_list,
          span,
          declaration=Present(declaration),
        ),
      )
    },
    () => {
      ignore(
        builder.export_named_declaration(empty, span, attributes=Present(empty)),
      )
    },
    () => {
      ignore(
        builder.export_named_declaration(empty, span, source=Present(reference)),
      )
    },
    () => ignore(builder.export_named_declaration(name_list, span)),
    () => {
      ignore(
        builder.export_named_declaration(
          reference_list,
          span,
          source=Present(literal),
        ),
      )
    },
    () => {
      ignore(
        builder.export_named_declaration(
          empty,
          span,
          source=Present(literal),
          attributes=invalid_attributes,
        ),
      )
    },
    () => {
      ignore(
        builder.export_named_declaration(
          empty,
          span,
          declaration=Present(block),
        ),
      )
    },
    () => ignore(builder.export_default_declaration(block, span)),
    () => ignore(builder.export_all_declaration(reference, span)),
    () => {
      ignore(
        builder.export_all_declaration(
          literal,
          span,
          exported=Present(reference),
        ),
      )
    },
    () => {
      ignore(
        builder.export_all_declaration(
          literal,
          span,
          attributes=invalid_attributes,
        ),
      )
    },
  ]
  let before = builder.data(declaration)
  let mut marker = builder.error_node({ start: 0, end: 0, })
  for operation in operations {
    try operation() catch {
      @ast.AstError::InvalidPayload => ()
      error => fail("wrong export rejection \{Repr(error)}")
    } noraise {
      _ => fail("invalid coupled export accepted")
    }
    let next = builder.error_node({ start: 0, end: 0, })
    assert_eq(next.raw(), marker.raw() + 1U)
    marker = next
    assert_eq(builder.data(declaration), before)
  }
  let tree = builder.finish(builder.program(builder.statement_list([]), span))
  tree.validate()
  assert_eq(tree.extras_count(), 10)
  for (words, all) in [(6, false), (4, true)] {
    let bounded = @ast.Builder(src, max_extras=words - 1)
    let string = bounded.string_literal({ start: 2, end: 5, })
    let empty = bounded.list([])
    try {
      if all {
        ignore(bounded.export_all_declaration(string, span))
      } else {
        ignore(
          bounded.export_named_declaration(empty, span, source=Present(string)),
        )
      }
    } catch {
      @ast.AstError::CapacityLimit => ()
      error => fail("wrong export capacity error \{Repr(error)}")
    } noraise {
      _ => fail("export fixed record exceeded capacity")
    }
    assert_eq(
      bounded.data(string),
      @ast.NodeData::StringLiteral({ start: 2, end: 5, }),
    )
  }
  println("exports-builder atomic-rejections=14 record-budget-rejections=2")
}

///|
test "export variable declarations read the kind word independently of list offsets" {
  for form in [@ast.VariableKind::Var, Let, Const, Using, AwaitUsing] {
    let builder = @ast.Builder(source(b"a=1"))
    let name = builder.identifier({ start: 0, end: 1, }, role=Binding)
    let number = builder.number({ start: 2, end: 3, })
    let item = builder.declarator(name, Some(number), { start: 0, end: 3, })
    let range = builder.list([item])
    let variable = builder.variables(form, range, { start: 0, end: 3, })
    let empty = builder.list([])
    if form is (Using | AwaitUsing) {
      try
        builder.export_named_declaration(
          empty,
          { start: 0, end: 3, },
          declaration=Present(variable),
        )
      catch {
        @ast.AstError::InvalidPayload => ()
        error => fail("wrong exported resource failure \{Repr(error)}")
      } noraise {
        _ => fail("resource declaration accepted as exported var/let/const")
      }
    } else {
      let exported = builder.export_named_declaration(
        empty,
        { start: 0, end: 3, },
        declaration=Present(variable),
      )
      let tree = builder.finish(
        builder.program(builder.statement_list([exported]), {
          start: 0,
          end: 3,
        }),
      )
      tree.validate()
      assert_eq(tree.child_at(exported, 0), variable)
    }
  }
  println("exports-variable-kinds ordinary=3 resource-rejections=2")
}
