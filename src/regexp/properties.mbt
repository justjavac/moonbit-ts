///|
#valtype
priv struct PropertyAlias {
  start : Int32
  length : Int32
  roles : UInt32
}

///|
fn property_value_character(value : Int32) -> Bool {
  value is (65..<91 | 97..<123 | 48..<58 | 95)
}

///|
fn Engine::property_token(self : Engine) -> @source.Span raise Halt {
  let start = self.cursor
  while property_value_character(self.peek()) {
    ignore(self.read())
  }
  { start, end: self.cursor, }
}

///|
fn Engine::property_compare(
  self : Engine,
  span : @source.Span,
  entry : PropertyAlias,
) -> Int32 raise Halt {
  let length = span.end - span.start
  self.charge(1)
  if length != entry.length {
    return length - entry.length
  }
  for offset in 0..<length {
    self.charge(1)
    let left = self.raw[span.start + offset].to_int()
    let right = property_spelling_pool[entry.start + offset].to_int()
    if left != right {
      return left - right
    }
  }
  0
}

///|
fn Engine::property_roles(
  self : Engine,
  span : @source.Span,
) -> UInt32 raise Halt {
  let mut lower = 0
  let mut upper = property_aliases.length()
  while lower < upper {
    self.charge(1)
    let middle = lower + (upper - lower) / 2
    let entry = property_aliases[middle]
    let comparison = self.property_compare(span, entry)
    if comparison < 0 {
      upper = middle
    } else if comparison > 0 {
      lower = middle + 1
    } else {
      return entry.roles
    }
  }
  0U
}

///|
fn Engine::property_escape(
  self : Engine,
  start : Int32,
) -> Character raise Halt {
  let negative = self.read() == 80 // P; caller already consumed backslash
  let mut may_strings = false
  if self.peek() != 123 {
    self.stop(InvalidProperty, start, self.cursor)
  }
  ignore(self.read()) // {
  let name = self.property_token()
  if name.start == name.end {
    self.stop(InvalidProperty, start, self.cursor)
  }
  if self.peek() == 61 {
    ignore(self.read()) // =
    let value = self.property_token()
    if value.start == value.end || self.peek() != 125 {
      self.stop(InvalidProperty, start, self.cursor)
    }
    ignore(self.read()) // }
    let name_roles = self.property_roles(name)
    let value_roles = self.property_roles(value)
    let allowed = if (name_roles & 1U) != 0U {
      (value_roles & 8U) != 0U
    } else if (name_roles & (2U | 4U)) != 0U {
      (value_roles & 16U) != 0U
    } else {
      false
    }
    if !allowed {
      self.stop(InvalidProperty, start, self.cursor)
    }
  } else {
    if self.peek() != 125 {
      self.stop(InvalidProperty, start, self.cursor)
    }
    ignore(self.read()) // }
    let roles = self.property_roles(name)
    if (roles & (8U | 32U)) == 0U {
      if (roles & 64U) != 0U && self.input.mode() == UnicodeSets && !negative {
        may_strings = true
      } else {
        self.stop(InvalidProperty, start, self.cursor)
      }
    }
  }
  Character::set(may_strings~)
}
