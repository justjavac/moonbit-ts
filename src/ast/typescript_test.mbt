///|
test "TypeScript nodes append stable IDs and expose direct source-order children" {
  for
    index, kind in [
      @ast.NodeKind::TypedVariableDeclarator,
      KeywordType,
      TypeReference,
      QualifiedTypeName,
    ] {
    let raw = 82U + index.reinterpret_as_uint()
    assert_eq(kind.id(), raw)
    assert_eq(@ast.NodeKind::from_id(raw), Some(kind))
  }
  assert_eq(@ast.NodeKind::from_id(8U), Some(VariableDeclarator))
  let source = @source.SourceText(
    b"let o: pkg.Name<number> = value;",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source, node_capacity=10, extras_capacity=3)
  let binding = builder.identifier({ start: 4, end: 5, }, role=Binding)
  let package_name = builder.identifier({ start: 7, end: 10, }, role=Reference)
  let type_name = builder.identifier({ start: 11, end: 15, }, role=Name)
  let qualified = builder.qualified_type_name(package_name, type_name, {
    start: 7,
    end: 15,
  })
  let argument = builder.keyword_type(Number, { start: 16, end: 22, })
  let arguments = builder.list([argument])
  let annotation = builder.type_reference(
    qualified,
    { start: 7, end: 23, },
    arguments~,
  )
  let value = builder.identifier({ start: 26, end: 31, })
  let declarator = builder.typed_declarator(binding, annotation, Some(value), {
    start: 4,
    end: 31,
  })
  let declarations = builder.list([declarator])
  let statement = builder.variables(Let, declarations, {
    start: 0,
    end: source.length(),
  })
  let root = builder.program(
    builder.list([statement]),
    { start: 0, end: source.length(), },
    lang=TypeScript,
  )
  let tree = builder.finish(root)
  tree.validate()
  assert_eq(tree.lang(), TypeScript)
  assert_eq(
    tree.data(declarator),
    TypedVariableDeclarator(binding, annotation, Some(value)),
  )
  assert_eq(tree.child_count(declarator), 3)
  assert_eq(tree.child_at(declarator, 0), binding)
  assert_eq(tree.child_at(declarator, 1), annotation)
  assert_eq(tree.child_at(declarator, 2), value)
  assert_eq(tree.data(annotation), TypeReference(qualified, arguments))
  assert_eq(tree.child_at(annotation, 0), qualified)
  assert_eq(tree.child_at(annotation, 1), argument)
  assert_eq(tree.raw_text(argument), b"number")
  assert_eq(tree.data(qualified), QualifiedTypeName(package_name, type_name))
  assert_eq(tree.identifier_role(type_name), Name)
  assert_eq(tree.extras_count(), 3)
}

///|
test "TypeScript builders reject invalid child kinds and unmarked missing types atomically" {
  let source = @source.SourceText(
    b"v:T",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let binding = builder.identifier({ start: 0, end: 1, }, role=Binding)
  let span : @source.Span = { start: 2, end: 3, }
  let keyword = builder.keyword_type(Any, span)
  let missing = builder.error_node({ start: 2, end: 2, })
  try
    builder.qualified_type_name(binding, keyword, { start: 0, end: 3, })
  catch {
    InvalidPayload => ()
    error => raise error
  } noraise {
    _ => fail("accepted a keyword node as a name segment")
  }
  let invalid_arguments = builder.list([binding])
  try builder.type_reference(binding, span, arguments=invalid_arguments) catch {
    InvalidPayload => ()
    error => raise error
  } noraise {
    _ => fail("accepted a value node as a type argument")
  }
  try
    builder.typed_declarator(binding, missing, None, { start: 0, end: 3, })
  catch {
    InvalidPayload => ()
    error => raise error
  } noraise {
    _ => fail("accepted an unmarked missing annotation")
  }
  let recovered = builder.typed_declarator(
    binding,
    missing,
    None,
    { start: 0, end: 3, },
    flags=@ast.RECOVERED,
  )
  assert_eq(recovered.raw(), missing.raw() + 1U)
  assert_eq(
    builder.data(recovered),
    TypedVariableDeclarator(binding, missing, None),
  )
}
