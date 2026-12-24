///|
/// Canonical attribute keys are raw scalar UTF-8 or explicitly decoded UTF-16 units.
#valtype
priv enum ModuleKey {
  Text(BytesView)
  Units(ArrayView[UInt16])
}

///|
/// One inline iterator step; 0x10000 denotes end/no pending code unit.
#valtype
priv struct ModuleKeyUnit {
  unit : UInt32
  offset : Int32
  pending : UInt32
}

///|
fn ModuleKey::next(
  self : ModuleKey,
  offset : Int32,
  pending : UInt32,
) -> ModuleKeyUnit {
  if pending != 0x10000U {
    return { unit: pending, offset, pending: 0x10000U, }
  }
  match self {
    Units(units) =>
      if offset >= units.length() {
        { unit: 0x10000U, offset, pending: 0x10000U, }
      } else {
        {
          unit: units[offset].to_uint(),
          offset: offset + 1,
          pending: 0x10000U,
        }
      }
    Text(bytes) => {
      if offset >= bytes.length() {
        return { unit: 0x10000U, offset, pending: 0x10000U, }
      }
      let rune = @source.decode_rune(bytes, offset)
      let offset = offset + rune.width
      if rune.code <= 0xffffU {
        { unit: rune.code, offset, pending: 0x10000U, }
      } else {
        let code = rune.code - 0x10000U
        {
          unit: 0xd800U + (code >> 10),
          offset,
          pending: 0xdc00U + (code & 0x3ffU),
        }
      }
    }
  }
}

///|
/// Plain identifier/string keys stay source views; only escapes request decoding.
fn Context::module_key(self : Context, token : @lexer.Token) -> ModuleKey raise {
  let source = self.scanner.source()
  let raw = source.slice(token.span).unwrap()
  self.charge(raw.length())
  if token.kind == StringLiteral {
    if (token.flags & @lexer.HAS_ESCAPE) == 0U {
      Text(raw[1:raw.length() - 1])
    } else {
      Units(token.string_text(source).units())
    }
  } else if (token.flags & @lexer.HAS_ESCAPE) == 0U {
    Text(raw)
  } else {
    Text(token.identifier_text(source))
  }
}

///|
fn Context::module_key_hash(
  self : Context,
  key : ModuleKey,
) -> UInt64 raise ParseStop {
  let mut offset = 0
  let mut pending = 0x10000U
  let mut hash = 0xcbf29ce484222325UL
  for ;; {
    let step = key.next(offset, pending)
    if step.unit == 0x10000U {
      break hash
    }
    self.charge(1)
    offset = step.offset
    pending = step.pending
    hash = (hash ^ step.unit.to_uint64()) * 0x100000001b3UL
  }
}

///|
fn Context::module_key_equal(
  self : Context,
  first : @lexer.Token,
  second : @lexer.Token,
) -> Bool raise {
  let left = self.module_key(first)
  let right = self.module_key(second)
  let mut a = 0
  let mut b = 0
  let mut left_pending = 0x10000U
  let mut right_pending = 0x10000U
  for ;; {
    let left_step = left.next(a, left_pending)
    let right_step = right.next(b, right_pending)
    self.charge(1)
    if left_step.unit != right_step.unit {
      break false
    }
    if left_step.unit == 0x10000U {
      break true
    }
    a = left_step.offset
    b = right_step.offset
    left_pending = left_step.pending
    right_pending = right_step.pending
  }
}

///|
/// Reuse charged parameter slots and key-token scratch; no new Context/frame fields.
fn Context::validate_import_attribute_keys(
  self : Context,
  base : Int32,
) -> Unit raise {
  let count = self.parameter_scratch.length() - base
  if count < 2 {
    return
  }
  let mut capacity = 4
  while capacity / 2 < count {
    self.charge(1)
    if capacity > 0x20000000 {
      raise WorkLimit
    }
    capacity *= 2
  }
  self.charge(capacity)
  let slots = self.parameter_slots.length()
  self.scratch_resize(self.parameter_slots, slots + capacity, {
    hash: 0UL,
    index: -1,
  })
  for index in base..<self.parameter_scratch.length() {
    let token = self.parameter_scratch[index]
    let key = self.module_key(token)
    let hash = self.module_key_hash(key)
    let mut slot = (hash & (capacity - 1).to_uint64()).to_int()
    for ;; {
      self.charge(1)
      let previous = self.parameter_slots[slots + slot]
      if previous.index < 0 {
        self.parameter_slots[slots + slot] = { hash, index, }
        break
      }
      if previous.hash == hash &&
        self.module_key_equal(self.parameter_scratch[previous.index], token) {
        self.error(DuplicateImportAttribute, token.span)
        break
      }
      slot = (slot + 1) & (capacity - 1)
    }
  }
  self.parameter_slots.truncate(slots)
}
