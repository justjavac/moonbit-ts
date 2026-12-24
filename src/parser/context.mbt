///|
/// Parser-only work-budget stop, converted to a structured result at the entry.
#derive(Debug)
priv suberror ParseStop {
  WorkLimit
  ScratchLimit
  RegExpLimit(@regexp.RegExpDiagnostic)
}

///|
/// A compact completed expression/statement and its current source extent.
#valtype
priv struct Parsed {
  id : @ast.NodeId
  start : Int32
  end : Int32
  facts : UInt32
}

///|
/// A simple assignment target in the current grammar frame.
const FACT_ASSIGNABLE : UInt32 = 1U

///|
/// Parentheses were consumed even when the AST node is omitted.
const FACT_GROUPED : UInt32 = 2U

///|
/// The target is an unqualified identifier, including parenthesized references.
const FACT_IDENTIFIER : UInt32 = 4U

///|
/// The ungrouped root is a UnaryExpression, forbidden left of exponentiation.
const FACT_UNARY : UInt32 = 8U

///|
/// The ungrouped root is && or ||.
const FACT_LOGICAL : UInt32 = 16U

///|
/// The ungrouped root is ??.
const FACT_NULLISH : UInt32 = 32U

///|
/// The identifier is eval/arguments, restricted as a strict assignment target.
const FACT_RESTRICTED_TARGET : UInt32 = 64U

///|
/// The completed ungrouped expression has an optional-chain extent.
const FACT_CHAIN : UInt32 = 128U

///|
/// An ungrouped import call is not a MemberExpression constructor target.
const FACT_NEW_FORBIDDEN : UInt32 = 256U

///|
/// The final member property is private, including a grouped/optional member.
const FACT_PRIVATE_MEMBER : UInt32 = 512U

///|
/// A bare private name is valid only at the left edge of a private-in check.
const FACT_PRIVATE_NAME : UInt32 = 1024U

///|
/// A required property name is represented by a recovery ErrorNode.
const FACT_MISSING_PROPERTY : UInt32 = 2048U

///|
/// A completed object property is a noncomputed __proto__ setter.
const FACT_PROTOTYPE_SETTER : UInt32 = 4096U

///|
/// The completed, unextended expression is a StringLiteral.
const FACT_STRING_LITERAL : UInt32 = 8192U

///|
/// Declaration metadata stays in the existing inline Parsed facts word.
const FACT_DECLARATION : UInt32 = 16384U

///|
/// The for-head declaration uses var.
const FACT_DECL_VAR : UInt32 = 32768U

///|
/// The for-head declaration uses const.
const FACT_DECL_CONST : UInt32 = 65536U

///|
/// The declaration head contains more than one declarator.
const FACT_DECL_MULTIPLE : UInt32 = 131072U

///|
/// At least one declaration head initializer is present.
const FACT_DECL_INITIALIZED : UInt32 = 262144U

///|
/// The first head binding is an ordinary BindingIdentifier.
const FACT_DECL_SIMPLE : UInt32 = 524288U

///|
/// A valid const head binding is missing an initializer.
const FACT_DECL_MISSING_INITIALIZER : UInt32 = 1048576U

///|
/// A StringLiteral statement has the exact unescaped use-strict spelling.
const FACT_USE_STRICT : UInt32 = 2097152U

///|
/// An ungrouped array/object cover may be reclassified by plain assignment.
const FACT_PATTERN_COVER : UInt32 = 4194304U

///|
/// The declaration uses a resource binding, independently of loop iteration.
const FACT_DECL_RESOURCE : UInt32 = 8388608U

///|
/// An ungrouped arrow has completed AssignmentExpression and cannot take a suffix.
const FACT_ARROW : UInt32 = 33554432U

///|
/// A TS type assertion becomes a simple assignment target when parenthesized.
const FACT_ASSERTION_TARGET : UInt32 = 67108864U

///|
/// A source-backed label frame; no decoded String or per-label heap record.
#valtype
priv struct LabelFrame {
  span : @source.Span
  escaped : Bool
  iteration : Bool
}

///|
/// One mutable parser with a shared scratch list for nested grammar productions.
priv struct Context {
  scanner : @lexer.Scanner
  builder : @ast.Builder
  diagnostics : Array[@diagnostics.Diagnostic]
  scratch : Array[@ast.NodeId]
  quasi_scratch : Array[@ast.NodeId]
  labels : Array[LabelFrame]
  legacy_directives : Array[@source.Span]
  parameter_scratch : Array[@lexer.Token]
  parameter_slots : Array[ParameterSlot]
  class_private_slots : Array[ClassPrivateSlot]
  groups : Array[GroupOrigin]
  rest_commas : Array[@ast.NodeId]
  cover_errors : Array[CoverError]
  lang : Lang
  source_type : SourceType
  resource_management : ResourceManagement
  source_phase : SourcePhaseImports
  deferred_imports : DeferredImports
  import_assertions : ImportAssertions
  preserve_parens : Bool
  max_depth : Int32
  max_steps : Int32
  max_scratch : Int32
  mut depth : Int32
  mut steps : Int32
  mut functions : Int32
  mut new_target : Bool
  mut super_property : Bool
  mut super_call : Bool
  mut await_context : Bool
  mut yield_context : Bool
  mut in_parameters : Bool
  mut class_initializer : ClassInitializer
  mut checkpoint_nonce : UInt64
  mut lexical_accounted : UInt64
  mut active_checkpoints : Array[ParserCheckpointMark]?
  mut rejected_arrows : Array[ArrowRejection]?
  mut arrow_rejection_count : Int32
  mut in_namespace : Bool
  mut strict : Bool
  mut loops : Int32
  mut switches : Int32
  mut label_base : Int32
  mut current : @lexer.Token
}

///|
/// Advance only on the grammar's explicit token-consumption path.
fn Context::advance(
  self : Context,
  goal~ : @lexer.LexicalGoal = Div,
) -> Unit raise ParseStop {
  self.charge(1)
  let next = self.scanner.next(goal~)
  self.speculative_bytes()
  self.current = next
}

///|
/// Charge extra lexical/metadata work before consuming the corresponding bytes.
fn Context::charge(self : Context, amount : Int32) -> Unit raise ParseStop {
  if amount < 0 || amount > self.max_steps - self.steps {
    raise WorkLimit
  }
  self.steps += amount
}

///|
/// Enter a bounded recursive grammar production.
fn Context::enter(self : Context) -> Unit raise ParseStop {
  if self.depth >= self.max_depth {
    raise WorkLimit
  }
  self.depth += 1
}

///|
/// Leave a completed production; raised stops discard the whole context.
fn Context::leave(self : Context) -> Unit {
  self.depth -= 1
}

///|
/// Retain an initial syntax diagnostic without formatting its message.
fn Context::error(
  self : Context,
  code : @diagnostics.Code,
  span : @source.Span,
) -> Unit {
  self.diagnostics.push(@diagnostics.Diagnostic(code, span))
}

///|
/// Require a delimiter without consuming a caller-owned synchronization token.
fn Context::expect(
  self : Context,
  kind : @lexer.TokenKind,
  spelling : String,
  goal~ : @lexer.LexicalGoal = Div,
) -> Bool raise ParseStop {
  if self.current.kind == kind &&
    (!kind.is_keyword() || (self.current.flags & @lexer.HAS_ESCAPE) == 0U) {
    self.advance(goal~)
    true
  } else {
    self.diagnostics.push(
      @diagnostics.Diagnostic(ExpectedToken, self.current.span, parameters=[
        Text(spelling),
      ]),
    )
    false
  }
}

///|
/// Classify binding/reference roles using independent await/yield grammar frames.
fn Context::identifier_allowed(self : Context, token : @lexer.Token) -> Bool {
  if !token.kind.is_identifier_name() {
    return false
  }
  let properties = token.kind.properties()
  if (properties & @lexer.CATEGORY_RESERVED) != 0U {
    return false
  }
  if (self.strict && (properties & @lexer.CATEGORY_STRICT) != 0U) ||
    (
      (self.source_type == Module || self.await_context) &&
      (properties & @lexer.CATEGORY_AWAIT_CONTEXT) != 0U
    ) ||
    (self.yield_context && token.kind == KwYield) {
    return false
  }
  true
}

///|
/// Complete a semicolon production without manufacturing an EmptyStatement.
///
/// An explicit semicolon extends the source span. EOF, a caller-owned closing
/// brace, or a line terminator can insert one only after the production has
/// finished; continuing expression syntax is consumed before this call.
fn Context::semicolon(
  self : Context,
  previous_end : Int32,
) -> Int32 raise ParseStop {
  if self.current.kind == Semicolon {
    let end = self.current.span.end
    self.advance()
    end
  } else if self.current.kind == Eof ||
    self.current.kind == RightBrace ||
    self.current.newline_before() {
    previous_end
  } else {
    ignore(self.expect(Semicolon, "';'"))
    previous_end
  }
}

///|
/// Copy one completed shared scratch slice into extras and restore its length.
fn Context::list(
  self : Context,
  base : Int32,
) -> @ast.IndexRange raise @ast.AstError {
  let range = self.builder.list(self.scratch[base:])
  self.scratch.truncate(base)
  range
}
