///|
/// Root language/goal types belong to the public AST owner, without duplicates.
pub using @ast {type Lang, type SourceType}

///|
/// Owning parse result with read-only diagnostics, tokens and source comments.
///
/// Tree owns SourceText. Optional token collection is off by default; comments
/// default to Collect. Syntax errors are values in diagnostics, not AstError.
pub struct ParseResult {
  tree : @ast.Tree
  lang : Lang
  source_type : SourceType
  resource_management : ResourceManagement
  source_phase : SourcePhaseImports
  deferred_imports : DeferredImports
  import_assertions : ImportAssertions
  priv diagnostics : Array[@diagnostics.Diagnostic]
  priv tokens : Array[@lexer.Token]
  priv comments : Array[@lexer.Comment]
}

///|
/// Assemble an immutable parse result from an externally constructed tree.
///
/// The tables are copied to detach them from mutable caller scratch. The
/// native parser can transfer its privately owned tables directly. Omitted
/// language/goal adopt the checked Program values. An inconsistent explicit
/// value is a structural InvalidPayload error; no contradictory result escapes.
pub fn ParseResult::from_tree(
  tree : @ast.Tree,
  lang? : Lang,
  source_type? : SourceType,
  resource_management~ : ResourceManagement = Disabled,
  source_phase~ : SourcePhaseImports = Disabled,
  deferred_imports~ : DeferredImports = Disabled,
  import_assertions~ : ImportAssertions = Disabled,
  diagnostics~ : ArrayView[@diagnostics.Diagnostic] = [],
  tokens~ : ArrayView[@lexer.Token] = [],
  comments~ : ArrayView[@lexer.Comment] = [],
) -> ParseResult raise @ast.AstError {
  guard tree.data(tree.root()) is Program(_, root_lang, root_goal) else {
    raise InvalidRoot
  }
  if (lang is Some(requested) && requested != root_lang) ||
    (source_type is Some(requested) && requested != root_goal) {
    raise InvalidPayload
  }
  {
    tree,
    lang: root_lang,
    source_type: root_goal,
    resource_management,
    source_phase,
    deferred_imports,
    import_assertions,
    diagnostics: diagnostics.to_owned(),
    tokens: tokens.to_owned(),
    comments: comments.to_owned(),
  }
}

///|
/// Read the immutable source snapshot retained by the tree.
pub fn ParseResult::source(self : ParseResult) -> @source.SourceText {
  self.tree.source()
}

///|
/// Read structural diagnostics without exposing mutable storage.
pub fn ParseResult::diagnostics(
  self : ParseResult,
) -> ArrayView[@diagnostics.Diagnostic] {
  self.diagnostics[:]
}

///|
/// Read tokens only when token collection was requested.
pub fn ParseResult::tokens(self : ParseResult) -> ArrayView[@lexer.Token] {
  self.tokens[:]
}

///|
/// Read retained comments; their contents remain source byte spans.
pub fn ParseResult::comments(self : ParseResult) -> ArrayView[@lexer.Comment] {
  self.comments[:]
}

///|
/// Whether parsing reported any error-severity diagnostic.
pub fn ParseResult::has_errors(self : ParseResult) -> Bool {
  self.diagnostics.any(diagnostic => diagnostic.severity == Error)
}
