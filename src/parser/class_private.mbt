///|
/// Reusable canonical private-name table; bits zero marks an empty inline slot.
#valtype
priv struct ClassPrivateSlot {
  hash : UInt64
  key : @ast.NodeId
  bits : UInt32
}

///|
/// Describe only the owning class's declarations, excluding nested syntax.
fn Context::class_private_element(
  self : Context,
  element : @ast.NodeId,
) -> ClassPrivateSlot raise {
  let empty : ClassPrivateSlot = {
    hash: 0UL,
    key: @ast.NodeId::from_index(0).unwrap(),
    bits: 0U,
  }
  let (key, form, is_static) = match self.builder.data(element) {
    PropertyDefinition(key, _, false, is_static) => (key, 1U, is_static)
    TypedPropertyDefinition(key, _, _, false, is_static) => (key, 1U, is_static)
    MethodDefinition(key, _, kind, false, is_static) =>
      (
        key,
        match kind {
          Get => 2U
          Set => 4U
          _ => 1U
        },
        is_static,
      )
    TypedMethodDefinition(key, fn_id, kind, false, is_static) if self.builder.kind(
        fn_id,
      ) ==
      FunctionExpression =>
      (
        key,
        match kind {
          Get => 2U
          Set => 4U
          _ => 1U
        },
        is_static,
      )
    _ => return empty
  }
  if self.builder.kind(key) != PrivateIdentifier {
    return empty
  }
  { hash: 0UL, key, bits: form | (if is_static { 8U } else { 0U }), }
}

///|
/// Canonical UTF-8 bytes stay source-backed unless an escape needs decoding.
fn Context::class_private_name(
  self : Context,
  key : @ast.NodeId,
  escaped : Bool,
) -> BytesView raise {
  let source = self.scanner.source()
  let span = self.builder.span(key)
  let raw = source.slice(span).unwrap()
  if escaped {
    self.charge(raw.length())
    let token : @lexer.Token = {
      kind: PrivateIdentifier,
      span,
      flags: @lexer.HAS_ESCAPE,
    }
    token.identifier_text(source) catch {
      _ => raw[1:]
    }
  } else {
    raw[1:]
  }
}

///|
/// Hash once and compare canonical bytes on a collision; only get/set can pair.
fn Context::register_class_private(
  self : Context,
  declaration : ClassPrivateSlot,
  mask : Int32,
) -> Bool raise {
  let raw = self.scanner
    .source()
    .slice(self.builder.span(declaration.key))
    .unwrap()
  self.charge(raw.length())
  let mut escaped = false
  for byte in raw {
    if byte == b'\\' {
      escaped = true
      break
    }
  }
  let name = self.class_private_name(declaration.key, escaped)
  self.charge(name.length())
  let hash = for byte in name; hash = 0xcbf29ce484222325UL {
    continue (hash ^ byte.to_uint64()) * 0x100000001b3UL
  } nobreak {
    hash
  }
  let bits = declaration.bits | (if escaped { 16U } else { 0U })
  for slot = (hash & mask.to_uint64()).to_int(); ; slot = (slot + 1) & mask {
    self.charge(1)
    let first = self.class_private_slots[slot]
    if first.bits == 0U {
      self.class_private_slots[slot] = { hash, key: declaration.key, bits, }
      return false
    }
    if first.hash == hash {
      let other = self.class_private_name(first.key, (first.bits & 16U) != 0U)
      self.charge(other.length())
      self.charge(name.length())
      if name == other {
        let previous_form = first.bits & 7U
        let next_form = bits & 7U
        if ((first.bits ^ bits) & 8U) == 0U &&
          (
            (previous_form == 2U && next_form == 4U) ||
            (previous_form == 4U && next_form == 2U)
          ) {
          self.class_private_slots[slot] = {
            ..first,
            bits: first.bits | next_form,
          }
          return false
        }
        self.error(DuplicatePrivateName, self.builder.span(declaration.key))
        return true
      }
    }
  }
}

///|
/// Validate a completed owning member range with scratch empty at every frontier.
fn Context::validate_class_private(
  self : Context,
  members : @ast.IndexRange,
  count : Int32,
) -> Bool raise {
  if count < 2 {
    return false
  }
  let mut capacity = 4
  while capacity / 2 < count {
    self.charge(1)
    if capacity > 0x20000000 {
      raise ParseStop::WorkLimit
    }
    capacity *= 2
  }
  self.charge(capacity)
  self.scratch_resize(self.class_private_slots, capacity, {
    hash: 0UL,
    key: @ast.NodeId::from_index(0).unwrap(),
    bits: 0U,
  })
  errdefer self.class_private_slots.truncate(0)
  let mut duplicate = false
  for index in 0..<members.length() {
    self.charge(1)
    let element = self.builder.list_at(members, index)
    let declaration = self.class_private_element(element)
    if declaration.bits != 0U &&
      self.register_class_private(declaration, capacity - 1) {
      self.builder.recover_node(element)
      duplicate = true
    }
  }
  self.class_private_slots.truncate(0)
  duplicate
}
