///|
#valtype
priv struct ClassFrame {
  start : Int32
  negative : Bool
  operation : ClassOperation
  terms : Int32
  need_right : Bool
  strings : Bool
}

///|
#derive(Eq)
priv enum ClassOperation {
  Initial
  Union
  Intersection
  Subtraction
}

///|
fn class_set_syntax(value : Int32) -> Bool {
  value is (40 | 41 | 91 | 93 | 123 | 125 | 47 | 45 | 92 | 124)
}

///|
fn class_set_double(value : Int32) -> Bool {
  value
  is (38
  | 33
  | 35
  | 36
  | 37
  | 42
  | 43
  | 44
  | 46
  | 58
  | 59
  | 60
  | 61
  | 62
  | 63
  | 64
  | 94
  | 96
  | 126)
}

///|
fn class_set_reserved(value : Int32) -> Bool {
  value
  is (38 | 45 | 33 | 35 | 37 | 44 | 58 | 59 | 60 | 61 | 62 | 64 | 96 | 126)
}

///|
/// Read only a ClassSetCharacter, excluding class escapes and q disjunctions.
fn Engine::set_character(
  self : Engine,
  code : RegExpCode,
) -> Character raise Halt {
  let start = self.cursor
  let next = self.peek()
  if next < 0 {
    self.stop(code, start, start)
  }
  if next == 92 {
    let following = self.ascii_at(self.cursor + 1)
    if following is (100 | 68 | 115 | 83 | 119 | 87 | 112 | 80 | 113) {
      ignore(self.read())
      self.stop(code, start, self.cursor)
    }
    return self.escape(true, true)
  }
  if class_set_syntax(next) {
    self.stop(code, start, start + 1)
  }
  if class_set_double(next) && self.ascii_at(self.cursor + 1) == next {
    self.stop(code, start, start + 2)
  }
  Character::scalar(self.read())
}

///|
/// Count each alternative up to two code points without retaining its contents.
fn Engine::class_string(self : Engine) -> Character raise Halt {
  let start = self.cursor
  self.consume(2) // backslash and q
  if self.peek() != 123 {
    self.stop(InvalidClassString, start, self.cursor)
  }
  ignore(self.read())
  let mut length = 0
  let mut strings = false
  for ;; {
    match self.peek() {
      -1 => self.stop(InvalidClassString, start, self.cursor)
      125 => {
        ignore(self.read())
        strings = strings || length != 1
        return Character::set(may_strings=strings)
      }
      124 => {
        ignore(self.read())
        strings = strings || length != 1
        length = 0
      }
      _ => {
        ignore(self.set_character(InvalidClassString))
        length = (length + 1).min(2)
      }
    }
  }
}

///|
/// Enter one nested v class using the shared group/class depth budget.
fn Engine::class_frame(self : Engine) -> ClassFrame raise Halt {
  let start = self.cursor
  self.enter()
  ignore(self.read()) // [
  let negative = self.peek() == 94
  if negative {
    ignore(self.read())
  }
  {
    start,
    negative,
    operation: Initial,
    terms: 0,
    need_right: false,
    strings: false,
  }
}

///|
/// Fold v grammar with compact frames; union OR, intersection AND, subtraction left.
fn Engine::unicode_class(self : Engine) -> Character raise Halt {
  let frames : Array[ClassFrame] = [self.class_frame()]
  for ready = false, operand = Character::scalar(0), start = self.cursor {
    let last = frames.length() - 1
    let frame = frames[last]
    if ready {
      let mut range = false
      if self.peek() == 45 && self.ascii_at(self.cursor + 1) != 45 {
        ignore(self.read())
        if operand.is_set {
          self.stop(InvalidRange, start, self.cursor)
        }
        let right = self.set_character(InvalidRange)
        if operand.value > right.value {
          self.stop(InvalidRange, start, self.cursor)
        }
        range = true
      }
      if range && frame.operation is (Intersection | Subtraction) {
        self.stop(InvalidRange, start, self.cursor)
      }
      let updated = if frame.terms == 0 {
        {
          ..frame,
          terms: 1,
          strings: operand.may_strings,
          operation: if range {
            Union
          } else {
            Initial
          },
        }
      } else if frame.need_right {
        let strings = match frame.operation {
          Intersection => frame.strings && operand.may_strings
          Subtraction => frame.strings
          _ => abort("invalid internal class operation")
        }
        { ..frame, terms: 2, strings, need_right: false, }
      } else {
        if frame.operation is (Intersection | Subtraction) {
          self.stop(InvalidUnicodeSet, start, self.cursor)
        }
        {
          ..frame,
          terms: 2,
          operation: Union,
          strings: frame.strings || operand.may_strings,
        }
      }
      self.charge(1)
      frames[last] = updated
      continue false, operand, start
    }
    let next = self.peek()
    if next < 0 {
      self.stop(UnterminatedClass, frame.start, self.cursor)
    }
    if next == 93 {
      if frame.need_right {
        self.stop(InvalidUnicodeSet, self.cursor, self.cursor + 1)
      }
      ignore(self.read())
      if frame.negative && frame.strings {
        self.stop(InvalidStringNegation, frame.start, self.cursor)
      }
      self.leave()
      // Scalar frames hold no references; truncate avoids the unused Some box.
      frames.truncate(last)
      let value = Character::set(may_strings=frame.strings)
      if frames.is_empty() {
        return value
      }
      continue true, value, frame.start
    }
    if (next == 38 || next == 45) && self.ascii_at(self.cursor + 1) == next {
      let operation = if next == 38 { Intersection } else { Subtraction }
      if frame.terms == 0 ||
        frame.need_right ||
        !(frame.operation == Initial || frame.operation == operation) {
        self.stop(InvalidUnicodeSet, self.cursor, self.cursor + 2)
      }
      self.consume(2)
      // ClassIntersection excludes a raw ampersand immediately after &&.
      if operation == Intersection && self.peek() == 38 {
        self.stop(InvalidUnicodeSet, self.cursor, self.cursor + 1)
      }
      self.charge(1)
      frames[last] = { ..frame, operation, need_right: true, }
      continue false, operand, start
    }
    if next == 91 {
      frames.push(self.class_frame())
      continue false, operand, start
    }
    let start = self.cursor
    let value = if next == 92 {
      if self.ascii_at(self.cursor + 1) == 113 {
        self.class_string()
      } else {
        self.escape(true, true)
      }
    } else {
      self.set_character(InvalidUnicodeSet)
    }
    continue true, value, start
  }
}
