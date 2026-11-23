///|
/// Class method form; async and generator bits live on its function value.
///
/// These stable IDs occupy the lowest two bits of MethodDefinition's third
/// hot word. Computed and static use the next two bits, so no member extras
/// record or per-method object is required.
#derive(Debug, Eq)
pub(all) enum MethodKind {
  Method
  Get
  Set
  Constructor
}

///|
/// Read the stable packed class-method form.
pub fn MethodKind::id(self : MethodKind) -> UInt32 {
  match self {
    Method => 0U
    Get => 1U
    Set => 2U
    Constructor => 3U
  }
}

///|
/// Reject unknown method-form IDs from untrusted payloads.
pub fn MethodKind::from_id(id : UInt32) -> MethodKind? {
  match id {
    0U => Some(Method)
    1U => Some(Get)
    2U => Some(Set)
    3U => Some(Constructor)
    _ => None
  }
}
