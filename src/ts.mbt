///|
/// Package version of the native toolkit.
///
/// Language support is tracked separately in PROGRESS.md; this constant does
/// not claim that the complete TypeScript frontend is implemented.
pub const VERSION : String = "0.1.0"

///|
/// Source snapshots and validated byte ranges exposed by the public toolkit.
pub using @source {type SourceText, type Span, type FileId, type Generation}

///|
/// Native source decoding and optional owning UTF-16 line/column indexing.
pub using @source {
  type Rune,
  type Utf8Error,
  type Position,
  type LineMap,
  type LineMapError,
  type InvalidUtf8Policy,
  decode_rune,
  validate_utf8,
}

///|
/// Compact AST identities and ranges used by builders and semantic tables.
pub using @ast {type NodeId, type IndexRange, type NodeRef, NULL_NODE}

///|
/// Native AST snapshots, typed fields and single-use builders.
pub using @ast {
  type Tree,
  type Builder,
  type NodeKind,
  type NodeData,
  type Operator,
  type OperatorPosition,
  type IdentifierRole,
  type PropertyKind,
  type MethodKind,
  type TemplateRole,
  type VariableKind,
  type ImportAttributes,
  type ImportPhase,
  type NodeSlot,
  type AstError,
  ASYNC,
  GENERATOR,
  ARROW_EXPRESSION_BODY,
  LEGACY_OCTAL_NUMBER,
  LEGACY_NON_OCTAL_NUMBER,
  LEGACY_OCTAL_STRING_ESCAPE,
  LEGACY_NON_OCTAL_STRING_ESCAPE,
  OPTIONAL_CALL,
  NEW_WITH_ARGUMENTS,
  FOR_AWAIT,
  DIRECTIVE,
  USE_STRICT_DIRECTIVE,
}

///|
/// Native token and comment value types.
pub using @lexer {
  type Token,
  type TokenKind,
  type Comment,
  type CommentKind,
  type CommentPolicy,
  type IdentifierError,
  type CookedText,
  type CookedStore,
  type LiteralError,
  type LexicalGoal,
  type RegExpParts,
  type RegExpError,
  type Scanner,
  type Checkpoint,
  type CheckpointError,
  type BulkPolicy,
}

///|
/// Owning regexp input and flag mode; pattern grammar follows the P2-06 tasks.
pub using @regexp {type RegExpInput, type RegExpMode, type RegExpInputError}

///|
/// Structural diagnostics are formatted only when requested.
pub using @diagnostics {
  type Diagnostic,
  type Code,
  type Severity,
  type Parameter,
}

///|
/// Explicit language goals and owning parse result contracts.
pub using @ast {type Lang, type SourceType}

///|
/// Owning parser results and explicitly versioned grammar profiles.
pub using @parser {
  type ResourceManagement,
  type SourcePhaseImports,
  type DeferredImports,
  type ImportAssertions,
  type ParseResult,
}

///|
/// Native prototype parse and print entry points.
pub using @parser {parse}

///|
pub using @codegen {print}
