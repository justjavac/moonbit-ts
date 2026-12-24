///|
/// Whether this schema kind can occupy a native statement-list slot.
///
/// This is a structural classification, including declarations and recovery.
/// Lexical declarations are allowed in lists but have stricter single-statement
/// positions; source-goal, strict and Annex B rules belong to the parser.
pub fn NodeKind::is_statement_list_item(self : NodeKind) -> Bool {
  match self {
    VariableStatement
    | ExpressionStatement
    | Block
    | FunctionDeclaration
    | ClassDeclaration
    | TypedClassDeclaration
    | TypeAliasDeclaration
    | InterfaceDeclaration
    | FunctionSignature
    | AmbientDeclaration
    | EnumDeclaration
    | NamespaceDeclaration
    | ImportDeclaration
    | ImportEqualsDeclaration
    | ExportEqualsDeclaration
    | ExportNamedDeclaration
    | ExportDefaultDeclaration
    | ExportAllDeclaration
    | ReturnStatement
    | EmptyStatement
    | ErrorNode
    | IfStatement
    | WhileStatement
    | DoWhileStatement
    | ForStatement
    | ForInStatement
    | ForOfStatement
    | SwitchStatement
    | TryStatement
    | WithStatement
    | ThrowStatement
    | BreakStatement
    | ContinueStatement
    | LabeledStatement
    | DebuggerStatement => true
    _ => false
  }
}

///|
/// Store a checked statement list in the shared extras buffer.
///
/// Each child must already exist and have a statement-list kind. Source order
/// is the input order, empty lists are valid, and invalid input changes no
/// buffers. Generic list remains available for expression and schema fragments.
pub fn Builder::statement_list(
  self : Builder,
  children : ArrayView[NodeId],
) -> IndexRange raise AstError {
  if self.closed {
    raise FrozenBuilder
  }
  if children.length() > self.max_extras - self.extras.length() {
    raise CapacityLimit
  }
  for child in children {
    self.check_child(child)
    let raw = self.hot[child.raw().reinterpret_as_int()].kind_flags & 0xffffU
    guard NodeKind::from_id(raw) is Some(kind) && kind.is_statement_list_item() else {
      raise InvalidPayload
    }
  }
  self.list(children)
}
