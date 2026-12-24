///|
/// Preserve the spelling of a mapped type's `readonly` or `?` modifier.
#derive(Debug, Eq)
pub(all) enum MappedModifier {
  Absent
  Bare
  Add
  Remove
}

///|
fn MappedModifier::bits(self : MappedModifier) -> UInt32 {
  match self {
    Absent => 0U
    Bare => 1U
    Add => 2U
    Remove => 3U
  }
}

///|
fn MappedModifier::from_bits(bits : UInt32) -> MappedModifier {
  match bits & 3U {
    0U => Absent
    1U => Bare
    2U => Add
    _ => Remove
  }
}

///|
fn valid_mapped_parameter(data : NodeData) -> Bool {
  data is TypeParameter(_, Some(_), None)
}

///|
/// Append a mapping key, optional name and value types, and type members.
///
/// The key is a TypeParameter with a constraint and no default. Both modifiers
/// retain their source spelling. Members preserve the original syntactic list.
pub fn Builder::mapped_type(
  self : Builder,
  parameter : NodeId,
  name_type : NodeId?,
  value_type : NodeId?,
  members : IndexRange,
  span : @source.Span,
  readonly_modifier~ : MappedModifier = Absent,
  optional~ : MappedModifier = Absent,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(MappedType, flags, span)
  let offset = self.extras.length()
  if 4 > self.max_extras - offset {
    raise CapacityLimit
  }
  if !valid_mapped_parameter(self.data(parameter)) {
    raise InvalidPayload
  }
  let name_word = self.type_slot(name_type, flags)
  let value_word = self.type_slot(value_type, flags)
  self.check_list(members)
  let recovered = (flags & RECOVERED) != 0U
  for i in 0..<members.length() {
    if !self
      .kind(self.list_at(members, i))
      .is_structural_child(MappedType, recovered) {
      raise InvalidPayload
    }
  }
  self.extras.push(name_word)
  self.extras.push(value_word)
  self.extras.push(members.start().reinterpret_as_uint())
  self.extras.push(members.length().reinterpret_as_uint())
  self.append(
    MappedType,
    parameter.raw(),
    offset.reinterpret_as_uint(),
    readonly_modifier.bits() | (optional.bits() << 2),
    span,
    flags,
  )
}

///|
fn project_mapped_type(
  node : HotNode,
  extras : Array[UInt32],
) -> NodeData raise AstError {
  if node.p2 > 15U {
    raise InvalidPayload
  }
  let offset = payload_range(extras, node.p1, 4U).start()
  MappedType(
    NodeId(node.p0),
    optional_node(extras[offset]),
    optional_node(extras[offset + 1]),
    payload_range(extras, extras[offset + 2], extras[offset + 3]),
    MappedModifier::from_bits(node.p2),
    MappedModifier::from_bits(node.p2 >> 2),
  )
}
