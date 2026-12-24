///|
pub const CLASS_COMPUTED : UInt32 = 4U

///|
pub const CLASS_STATIC : UInt32 = 8U

///|
pub const CLASS_PUBLIC : UInt32 = 16U

///|
pub const CLASS_PROTECTED : UInt32 = 32U

///|
pub const CLASS_PRIVATE : UInt32 = 64U

///|
pub const CLASS_READONLY : UInt32 = 128U

///|
pub const CLASS_OVERRIDE : UInt32 = 256U

///|
pub const CLASS_DECLARE : UInt32 = 512U

///|
pub const CLASS_ABSTRACT : UInt32 = 1024U

///|
pub const CLASS_OPTIONAL : UInt32 = 2048U

///|
pub const CLASS_DEFINITE : UInt32 = 4096U

///|
pub const CLASS_ACCESSIBILITY : UInt32 = CLASS_PUBLIC |
  CLASS_PROTECTED |
  CLASS_PRIVATE

///|
pub const CLASS_MODIFIERS : UInt32 = CLASS_ACCESSIBILITY |
  CLASS_READONLY |
  CLASS_OVERRIDE |
  CLASS_DECLARE |
  CLASS_ABSTRACT

///|
const CLASS_PROPERTY_FLAGS : UInt32 = CLASS_MODIFIERS |
  CLASS_OPTIONAL |
  CLASS_DEFINITE |
  CLASS_COMPUTED |
  CLASS_STATIC

///|
fn NodeKind::is_class_key(self : NodeKind, flags : UInt32) -> Bool {
  (flags & CLASS_COMPUTED) != 0U ||
  self
  is (Identifier
  | PrivateIdentifier
  | StringLiteral
  | NumericLiteral
  | BigIntLiteral) ||
  (self == ErrorNode && (flags & RECOVERED) != 0U)
}

///|
/// Store the source-ordered key, optional type annotation, and initializer.
/// Physical fields are direct IDs. Staticness, key shape and prefixes use flags.
pub fn Builder::typed_property_definition(
  self : Builder,
  key : NodeId,
  annotation : NodeId?,
  value : NodeId?,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if !self.kind(key).is_class_key(flags) {
    raise InvalidPayload
  }
  if value is Some(value) {
    self.check_child(value)
  }
  self.append(
    TypedPropertyDefinition,
    key.raw(),
    self.type_slot(annotation, flags),
    value.map_or(NULL_NODE, id => id.raw()),
    span,
    flags,
  )
}
