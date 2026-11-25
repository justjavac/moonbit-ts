///|
/// A syntax decision, a finite resource stop, or a rule awaiting a later P2-06 task.
/// Unsupported never certifies a pattern as valid and is removed by the complete
/// validator milestone. Invalid includes raw source encoding failures.
#derive(Debug, Eq)
pub(all) enum RegExpStatus {
  Valid
  Invalid
  Limited
  Unsupported
}

///|
/// Stable structured reasons in UTF-8 source coordinates, independent of a VM's
/// error text. Budget stops and temporary unsupported rules are separate from
/// syntax errors; exact spelling and decoded character values stay in the source.
#derive(Debug, Eq)
pub(all) enum RegExpCode {
  InvalidUtf8
  UnexpectedCharacter
  InvalidGroup
  UnterminatedGroup
  UnterminatedClass
  UnterminatedEscape
  InvalidEscape
  InvalidReference
  InvalidQuantifier
  QuantifierOutOfOrder
  NothingToRepeat
  InvalidRange
  WorkLimit
  DepthLimit
  CaptureLimit
  UnsupportedGroup
  UnsupportedReference
  UnsupportedProperty
  UnsupportedUnicodeSet
  InvalidName
  UnboundName
  DuplicateName
  InvalidModifiers
  InvalidProperty
  InvalidUnicodeSet
  InvalidClassString
  InvalidStringNegation
}

///|
/// One immutable reason and a half-open byte span within the original input
/// source. Empty spans identify EOF or a resource stop before the next character.
#valtype
#derive(Debug, Eq)
pub struct RegExpDiagnostic {
  code : RegExpCode
  span : @source.Span
}

///|
/// An owning validation result. Invalid/Limited/Unsupported stop at the first
/// issue; work and captures describe completed work, and peak_depth is the
/// deepest successfully entered frame. No matching or regexp AST is produced.
pub struct RegExpValidation {
  priv original : RegExpInput
  priv decision : RegExpStatus
  priv issues : Array[RegExpDiagnostic]
  priv consumed_work : Int32
  priv counted_captures : Int32
  priv deepest_frame : Int32
}

///|
/// Keep the exact immutable source revision, byte range, flags and character mode.
pub fn RegExpValidation::input(self : RegExpValidation) -> RegExpInput {
  self.original
}

///|
/// Return the complete decision; only Valid certifies the implemented grammar.
pub fn RegExpValidation::status(self : RegExpValidation) -> RegExpStatus {
  self.decision
}

///|
/// Return an owning read-only view; retaining it keeps diagnostics alive.
pub fn RegExpValidation::diagnostics(
  self : RegExpValidation,
) -> ArrayView[RegExpDiagnostic] {
  self.issues[:]
}

///|
/// Report all successful charges, including unsuccessful syntax lookahead.
pub fn RegExpValidation::work(self : RegExpValidation) -> Int32 {
  self.consumed_work
}

///|
/// Return the capture registrations completed by the source prepass.
pub fn RegExpValidation::captures(self : RegExpValidation) -> Int32 {
  self.counted_captures
}

///|
/// Return the maximum successfully entered group/class depth, excluding the root.
pub fn RegExpValidation::peak_depth(self : RegExpValidation) -> Int32 {
  self.deepest_frame
}

///|
priv suberror Halt {
  Stop(RegExpStatus, RegExpCode, @source.Span)
}
