///|
/// Reusable native digest/index slots; collisions always compare actual names.
#valtype
priv struct ParameterSlot {
  hash : UInt64
  index : Int32
}

///|
/// Traverse only binding targets, never computed keys or default initializers.
fn Context::collect_parameter_names(
  self : Context,
  id : @ast.NodeId,
) -> Unit raise {
  self.enter()
  self.charge(1)
  match self.builder.data(id) {
    Identifier(span) => {
      let source = self.scanner.source()
      let raw = source.slice(span).unwrap()
      self.charge(raw.length())
      let mut escaped = false
      for byte in raw {
        if byte == b'\\' {
          escaped = true
          break
        }
      }
      let token : @lexer.Token = {
        kind: Identifier,
        flags: if escaped {
          @lexer.HAS_ESCAPE
        } else {
          0U
        },
        span,
      }
      let name = if escaped {
        self.charge(raw.length())
        token.identifier_text(source)
      } else {
        raw
      }
      self.scratch_push(self.parameter_scratch, {
        ..token,
        kind: @lexer.keyword(name).unwrap_or(Identifier),
      })
    }
    ArrayPattern(items) | ObjectPattern(items) =>
      for index in 0..<items.length() {
        self.collect_parameter_names(self.builder.list_at(items, index))
      }
    AssignmentPattern(target, _)
    | TypedParameter(target, _, _)
    | RestElement(target)
    | PatternProperty(_, target, _, _) => self.collect_parameter_names(target)
    _ => ()
  }
  self.leave()
}

///|
/// Hash canonical bytes once for lookup, decoding only escaped source spelling.
fn Context::parameter_hash(
  self : Context,
  token : @lexer.Token,
) -> UInt64 raise {
  let source = self.scanner.source()
  let raw = source.slice(token.span).unwrap()
  let name = if (token.flags & @lexer.HAS_ESCAPE) != 0U {
    self.charge(raw.length())
    token.identifier_text(source)
  } else {
    raw
  }
  self.charge(name.length())
  for byte in name; hash = 0xcbf29ce484222325UL {
    continue (hash ^ byte.to_uint64()) * 0x100000001b3UL
  } nobreak {
    hash
  }
}

///|
/// Register a source-order binding in a charged, collision-safe slot slice.
fn Context::register_parameter(
  self : Context,
  index : Int32,
  hash : UInt64,
  base : Int32,
  mask : Int32,
  duplicate_code~ : @diagnostics.Code = DuplicateParameter,
) -> Unit raise {
  let token = self.parameter_scratch[index]
  let mut slot = (hash & mask.to_uint64()).to_int()
  for ;; {
    self.charge(1)
    let previous = self.parameter_slots[base + slot]
    if previous.index < 0 {
      self.parameter_slots[base + slot] = { hash, index, }
      break
    }
    if previous.hash == hash {
      let first = self.parameter_scratch[previous.index]
      if self.label_matches(
          {
            span: first.span,
            escaped: (first.flags & @lexer.HAS_ESCAPE) != 0U,
            iteration: false,
          },
          token,
        ) {
        self.error(duplicate_code, token.span)
        break
      }
    }
    slot = (slot + 1) & mask
  }
}

///|
/// Strict or non-simple lists reject canonical duplicates in source order.
fn Context::validate_parameter_names(
  self : Context,
  base : Int32,
  duplicates~ : Bool,
  strict_names~ : Bool = true,
  duplicate_code~ : @diagnostics.Code = DuplicateParameter,
) -> Unit raise {
  if strict_names && self.strict {
    for index in base..<self.parameter_scratch.length() {
      self.strict_binding_name(self.parameter_scratch[index])
    }
  }
  let count = self.parameter_scratch.length() - base
  if !duplicates || count < 2 {
    return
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
  let slots = self.parameter_slots.length()
  self.scratch_resize(self.parameter_slots, slots + capacity, {
    hash: 0UL,
    index: -1,
  })
  for index in base..<self.parameter_scratch.length() {
    let hash = self.parameter_hash(self.parameter_scratch[index])
    self.register_parameter(index, hash, slots, capacity - 1, duplicate_code~)
  }
  self.parameter_slots.truncate(slots)
}
