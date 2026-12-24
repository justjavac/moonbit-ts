///|
/// A syntax decision or a finite resource stop for native source validation.
/// Valid certifies grammar, Invalid includes raw source encoding failures, and
/// Limited preserves successful work before a configured resource limit.
#derive(Debug, Eq)
pub(all) enum RegExpStatus {
  Valid
  Invalid
  Limited
}

///|
/// Stable structured reasons in UTF-8 source coordinates, independent of a VM's
/// error text. Budget stops are separate from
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
  InvalidName
  UnboundName
  DuplicateName
  InvalidModifiers
  InvalidProperty
  InvalidUnicodeSet
  InvalidClassString
  InvalidStringNegation
  ScratchLimit
}

///|
/// Stable structural reason identity, independent of enum representation.
///
/// Existing IDs are never reused. Parser diagnostics retain this identity in
/// an integer parameter without allocating or formatting an error message.
///
/// ```mbt check
/// test {
///   assert_eq(@regexp.RegExpCode::InvalidRange.id(), 12U)
///   assert_eq(@regexp.RegExpCode::WorkLimit.id(), 13U)
/// }
/// ```
pub fn RegExpCode::id(self : RegExpCode) -> UInt32 {
  match self {
    InvalidUtf8 => 1U
    UnexpectedCharacter => 2U
    InvalidGroup => 3U
    UnterminatedGroup => 4U
    UnterminatedClass => 5U
    UnterminatedEscape => 6U
    InvalidEscape => 7U
    InvalidReference => 8U
    InvalidQuantifier => 9U
    QuantifierOutOfOrder => 10U
    NothingToRepeat => 11U
    InvalidRange => 12U
    WorkLimit => 13U
    DepthLimit => 14U
    CaptureLimit => 15U
    InvalidName => 16U
    UnboundName => 17U
    DuplicateName => 18U
    InvalidModifiers => 19U
    InvalidProperty => 20U
    InvalidUnicodeSet => 21U
    InvalidClassString => 22U
    InvalidStringNegation => 23U
    ScratchLimit => 24U
  }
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
/// An owning validation result. Invalid/Limited stop at the first
/// issue; work and captures describe completed work, and peak_depth is the
/// deepest successfully entered frame. No matching or regexp AST is produced.
#warnings("-pub_struct_all_private")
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
