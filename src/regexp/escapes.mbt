///|
fn hex_digit(value : Int32) -> Int32 {
  match value {
    48..<58 => value - 48
    65..<71 => value - 55
    97..<103 => value - 87
    _ => -1
  }
}

///|
fn decimal(value : Int32) -> Bool {
  value >= 48 && value <= 57
}

///|
fn syntax_character(value : Int32) -> Bool {
  value
  is (94 | 36 | 92 | 46 | 42 | 43 | 63 | 40 | 41 | 91 | 93 | 123 | 125 | 124)
}

///|
fn Engine::fixed_hex(
  self : Engine,
  offset : Int32,
  width : Int32,
) -> Int32 raise Halt {
  if offset < 0 ||
    offset > self.raw.length() ||
    width > self.raw.length() - offset {
    self.charge(1)
    return -1
  }
  let mut value = 0
  for index in 0..<width {
    let digit = hex_digit(self.ascii_at(offset + index))
    if digit < 0 {
      return -1
    }
    value = value * 16 + digit
  }
  value
}

///|
fn Engine::consume(self : Engine, width : Int32) -> Unit raise Halt {
  for _ in 0..<width {
    ignore(self.read())
  }
}

///|
fn Engine::octal(self : Engine) -> Int32 raise Halt {
  let first = self.read()
  if first >= 56 {
    return first
  }
  let limit = if first <= 51 { 3 } else { 2 }
  let mut value = first - 48
  for _ in 1..<limit {
    let next = self.peek()
    if next < 48 || next > 55 {
      break
    }
    value = value * 8 + self.read() - 48
  }
  value
}

///|
fn Engine::escape(
  self : Engine,
  in_class : Bool,
  unicode : Bool,
) -> Character raise Halt {
  let start = self.cursor
  ignore(self.read()) // backslash
  let next = self.peek()
  if next < 0 {
    self.stop(UnterminatedEscape, start, self.cursor)
  }
  if next is (100 | 68 | 115 | 83 | 119 | 87) {
    ignore(self.read())
    return { value: 0, is_set: true, }
  }
  if unicode && next is (112 | 80) {
    self.stop(UnsupportedProperty, start, (start + 2).min(self.raw.length()))
  }
  if next == 107 && !in_class && (unicode || self.has_names) {
    ignore(self.read())
    if self.peek() != 60 {
      self.stop(InvalidReference, start, self.cursor)
    }
    ignore(self.read())
    let (name, _) = self.group_name()
    self.name_store().reference(self, name, { start, end: self.cursor, })
    return { value: 0, is_set: true, }
  }
  if next == 107 && in_class && self.has_names && !unicode {
    ignore(self.read())
    self.stop(InvalidEscape, start, self.cursor)
  }
  if decimal(next) {
    if next == 48 {
      if unicode {
        ignore(self.read())
        if decimal(self.peek()) {
          self.stop(InvalidEscape, start, self.cursor)
        }
        return { value: 0, is_set: false, }
      }
      return { value: self.octal(), is_set: false, }
    }
    if !in_class {
      let digits_start = self.cursor
      let mut value = 0
      let mut over = false
      for ;; {
        let digit = self.peek() - 48
        if digit < 0 || digit > 9 {
          break
        }
        if value > self.budget.captures / 10 ||
          (
            value == self.budget.captures / 10 &&
            digit > self.budget.captures % 10
          ) {
          over = true
        }
        if !over {
          value = value * 10 + digit
        }
        ignore(self.read())
      }
      if !over {
        return { value, is_set: true, }
      }
      if unicode {
        self.stop(InvalidReference, start, self.cursor)
      }
      self.cursor = digits_start // charges remain consumed
    } else if unicode {
      ignore(self.read())
      self.stop(InvalidEscape, start, self.cursor)
    }
    return { value: self.octal(), is_set: false, }
  }
  let control = match next {
    102 => 12
    110 => 10
    114 => 13
    116 => 9
    118 => 11
    98 if in_class => 8
    _ => -1
  }
  if control >= 0 {
    ignore(self.read())
    return { value: control, is_set: false, }
  }
  if next == 99 {
    let following = self.ascii_at(self.cursor + 1)
    if following is (65..<91 | 97..<123) ||
      (!unicode && in_class && (decimal(following) || following == 95)) {
      self.consume(2)
      return { value: following % 32, is_set: false, }
    }
    if unicode {
      ignore(self.read())
      self.stop(InvalidEscape, start, self.cursor)
    }
    return { value: 92, is_set: false, } // Annex B ExtendedAtom, c remains
  }
  if next == 120 {
    let value = self.fixed_hex(self.cursor + 1, 2)
    if value >= 0 {
      self.consume(3)
      return { value, is_set: false, }
    }
    if unicode {
      ignore(self.read())
      self.stop(InvalidEscape, start, self.cursor)
    }
  }
  if next == 117 {
    if unicode && self.ascii_at(self.cursor + 1) == 123 {
      self.consume(2)
      let mut value = 0
      let mut digits = 0
      let mut over = false
      for ;; {
        let digit = hex_digit(self.peek())
        if digit < 0 {
          break
        }
        if value > 0x10ffff / 16 ||
          (value == 0x10ffff / 16 && digit > 0x10ffff % 16) {
          over = true
        }
        if !over {
          value = value * 16 + digit
        }
        digits += 1
        ignore(self.read())
      }
      if digits == 0 || self.peek() != 125 {
        self.stop(InvalidEscape, start, self.cursor)
      }
      ignore(self.read())
      if over {
        self.stop(InvalidEscape, start, self.cursor)
      }
      return { value, is_set: false, }
    }
    let first = self.fixed_hex(self.cursor + 1, 4)
    if first >= 0 {
      self.consume(5)
      if unicode &&
        first >= 0xd800 &&
        first <= 0xdbff &&
        self.ascii_at(self.cursor) == 92 &&
        self.ascii_at(self.cursor + 1) == 117 {
        let second = self.fixed_hex(self.cursor + 2, 4)
        if second >= 0xdc00 && second <= 0xdfff {
          self.consume(6)
          return {
            value: 0x10000 + ((first - 0xd800) << 10) + second - 0xdc00,
            is_set: false,
          }
        }
      }
      return { value: first, is_set: false, }
    }
    if unicode {
      ignore(self.read())
      self.stop(InvalidEscape, start, self.cursor)
    }
  }
  if unicode &&
    !syntax_character(next) &&
    next != 47 &&
    !(in_class && next == 45) {
    ignore(self.read())
    self.stop(InvalidEscape, start, self.cursor)
  }
  { value: self.read(), is_set: false, }
}
