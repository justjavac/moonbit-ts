///|
/// Package version of the native toolkit.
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
  type TypeKeyword,
  type TypeOperator,
  type MappedModifier,
  type ImportAttributes,
  type ImportPhase,
  type NodeSlot,
  type AstError,
  ASYNC,
  GENERATOR,
  ARROW_EXPRESSION_BODY,
  TYPE_ARGUMENTS_PRESENT,
  TYPEOF_IMPORT_TYPE,
  TYPE_ONLY_MODULE,
  PARAMETER_OPTIONAL,
  PARAMETER_REST,
  THIS_PARAMETER,
  TUPLE_OPTIONAL,
  TUPLE_REST,
  TYPE_MEMBER_OPTIONAL,
  TYPE_MEMBER_READONLY,
  TYPE_MEMBER_COMPUTED,
  ABSTRACT_CONSTRUCTOR,
  ASSERTS_PREDICATE,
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
/// Owning regexp inputs and validation decisions from the public regexp package.
pub using @regexp {
  type RegExpInput,
  type RegExpMode,
  type RegExpInputError,
  type RegExpStatus,
  type RegExpCode,
  type RegExpDiagnostic,
  type RegExpValidation,
}

///|
/// Validate an owning native pattern span with explicit work/depth/capture limits.
///
/// Only a Valid status certifies the implemented grammar. Limited preserves the
/// work already consumed, and Invalid includes syntax and raw UTF-8 failures. All
/// Legacy/u/v rules use these three outcomes without a placeholder state. Negative
/// limits raise InvalidLimits. The parser uses the same validator for literals.
///
/// ```mbt check
/// test {
///   let source = @ts.SourceText(
///     b"a{2,4}",
///     file_id=@ts.FileId::from_index(0).unwrap(),
///   )
///   let result = @ts.validate_regexp(
///     @ts.RegExpInput(source, { start: 0, end: source.length(), }, flags=32U),
///     max_work=1000,
///     max_depth=16,
///     max_captures=16,
///   )
///   assert_eq(result.status(), @ts.RegExpStatus::Valid)
/// }
/// ```
pub fn validate_regexp(
  input : RegExpInput,
  max_work~ : Int32,
  max_depth~ : Int32,
  max_captures~ : Int32,
) -> RegExpValidation raise RegExpInputError {
  @regexp.validate(input, max_work~, max_depth~, max_captures~)
}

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
/// Native JavaScript and TypeScript parser.
pub using @parser {parse}

///|
/// Print a valid AST in its original language.
pub using @codegen {print}
