///|
fn modifier_bit(value : Int32) -> UInt32 {
  match value {
    105 => 1U
    109 => 2U
    115 => 4U
    _ => 0U
  }
}

///|
fn Engine::modifiers(self : Engine, start : Int32) -> Unit raise Halt {
  let mut enabled = 0U
  let mut disabled = 0U
  for ;; {
    let bit = modifier_bit(self.peek())
    if bit == 0U {
      break
    }
    if (enabled & bit) != 0U {
      self.stop(InvalidModifiers, start, self.cursor)
    }
    enabled = enabled | bit
    ignore(self.read())
  }
  if self.peek() == 45 {
    ignore(self.read())
    for ;; {
      let bit = modifier_bit(self.peek())
      if bit == 0U {
        break
      }
      if (disabled & bit) != 0U {
        self.stop(InvalidModifiers, start, self.cursor)
      }
      disabled = disabled | bit
      ignore(self.read())
    }
    if (enabled | disabled) == 0U || (enabled & disabled) != 0U {
      self.stop(InvalidModifiers, start, self.cursor)
    }
  }
  if self.peek() != 58 {
    self.stop(InvalidGroup, start, self.cursor)
  }
  ignore(self.read())
}
