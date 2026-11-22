///|
/// Explicit memory-input language mode, extended independently of native target.
#derive(Debug, Eq)
pub(all) enum Lang {
  JavaScript
  Jsx
  TypeScript
  Tsx
}

///|
/// JavaScript source goal; the prototype grammar documents its supported modes.
#derive(Debug, Eq)
pub(all) enum SourceType {
  Module
  Script
  CommonJs
}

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
  priv diagnostics : Array[@diagnostics.Diagnostic]
  priv tokens : Array[@lexer.Token]
  priv comments : Array[@lexer.Comment]
}

///|
/// Assemble an immutable parse result from an externally constructed tree.
///
/// The tables are copied to detach them from mutable caller scratch. The
/// native parser can transfer its privately owned tables directly.
pub fn ParseResult::from_tree(
  tree : @ast.Tree,
  lang~ : Lang,
  source_type~ : SourceType = Module,
  resource_management~ : ResourceManagement = Disabled,
  diagnostics~ : ArrayView[@diagnostics.Diagnostic] = [],
  tokens~ : ArrayView[@lexer.Token] = [],
  comments~ : ArrayView[@lexer.Comment] = [],
) -> ParseResult {
  {
    tree,
    lang,
    source_type,
    resource_management,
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
