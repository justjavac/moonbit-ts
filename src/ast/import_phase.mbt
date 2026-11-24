///|
/// Stage requested by a static declaration or dynamic import expression.
///
/// Evaluate is the ECMA-262 default (word 0). Source and Defer use words 1
/// and 2 in the existing third hot slot, with no separate phase node or list.
/// Grammar versions belong to parser options; this type describes syntax.
#derive(Debug, Eq)
pub(all) enum ImportPhase {
  Evaluate
  Source
  Defer
}

///|
/// Read the stable scalar encoding used in the native AST schema.
pub fn ImportPhase::id(self : ImportPhase) -> UInt32 {
  match self {
    Evaluate => 0U
    Source => 1U
    Defer => 2U
  }
}

///|
fn checked_import_phase(raw : UInt32) -> ImportPhase raise AstError {
  match raw {
    0U => Evaluate
    1U => Source
    2U => Defer
    _ => raise InvalidPayload
  }
}

///|
/// Read an import's phase without allocating a node or changing its child edges.
///
/// Only ImportDeclaration and ImportExpression carry this scalar. Other kinds
/// and unknown raw encodings raise InvalidPayload. Evaluate is preserved by
/// older builders that omit their phase parameter.
///
/// ```mbt check
/// test {
///   let source = @source.SourceText(
///     b"'m'",
///     file_id=@source.FileId::from_index(0).unwrap(),
///   )
///   let b = @ast.Builder(source)
///   let s = b.string_literal({ start: 0, end: 3, })
///   let call = b.import_expression(s, None, { start: 0, end: 3, }, phase=Source)
///   let statement = b.expression_statement(call, { start: 0, end: 3, })
///   let root = b.program(b.list([statement]), { start: 0, end: 3, })
///   let tree = b.finish(root)
///   assert_eq(tree.import_phase(call), @ast.ImportPhase::Source)
/// }
/// ```
pub fn Tree::import_phase(
  self : Tree,
  id : NodeId,
) -> ImportPhase raise AstError {
  if !(self.kind(id) is (ImportDeclaration | ImportExpression)) {
    raise InvalidPayload
  }
  checked_import_phase(self.record(id).p2)
}
