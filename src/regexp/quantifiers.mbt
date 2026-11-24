///|
// Decimal MV comparison without materializing digits or overflowing integers.
fn Engine::greater_decimal(
  self : Engine,
  left_start : Int32,
  left_end : Int32,
  right_start : Int32,
  right_end : Int32,
) -> Bool raise Halt {
  let mut left = left_start
  let mut right = right_start
  while left < left_end && self.ascii_at(left) == 48 {
    left += 1
  }
  while right < right_end && self.ascii_at(right) == 48 {
    right += 1
  }
  let length = left_end - left
  if length != right_end - right {
    return length > right_end - right
  }
  for index in 0..<length {
    let a = self.ascii_at(left + index)
    let b = self.ascii_at(right + index)
    if a != b {
      return a > b
    }
  }
  false
}

///|
// A malformed Legacy brace stays a source character; work spent probing it is
// retained. A complete quantifier can never be reinterpreted as a literal brace.
fn Engine::quantifier(self : Engine) -> Bool raise Halt {
  let start = self.cursor
  let next = self.peek()
  if next is (42 | 43 | 63) {
    ignore(self.read())
    if self.peek() == 63 {
      ignore(self.read())
    }
    return true
  }
  let mut offset = start + 1
  let left_start = offset
  while decimal(self.ascii_at(offset)) {
    offset += 1
  }
  let left_end = offset
  let mut right_start = offset
  let mut right_end = offset
  let mut bounded = false
  if self.ascii_at(offset) == 44 {
    offset += 1
    right_start = offset
    while decimal(self.ascii_at(offset)) {
      offset += 1
    }
    right_end = offset
    bounded = right_start < right_end
  }
  if left_start == left_end || self.ascii_at(offset) != 125 {
    if self.input.mode() != Legacy {
      self.stop(InvalidQuantifier, start, offset.min(self.raw.length()))
    }
    return false
  }
  if bounded &&
    self.greater_decimal(left_start, left_end, right_start, right_end) {
    self.stop(QuantifierOutOfOrder, start, offset + 1)
  }
  // Each digit/delimiter has already been charged by the probe above.
  self.cursor = offset + 1
  if self.peek() == 63 {
    ignore(self.read())
  }
  true
}
