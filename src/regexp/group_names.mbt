///|
fn Engine::name_scalar(self : Engine) -> UInt32 raise Halt {
  self.charge(1)
  let start = self.cursor
  let rune = @source.decode_rune(self.raw, start)
  if !rune.valid {
    self.stop(InvalidName, start, start + (self.raw.length() - start).min(1))
  }
  self.cursor += rune.width
  rune.code
}

///|
// GroupName always applies Unicode escape/scalar rules, including Legacy patterns.
fn Engine::group_name(self : Engine) -> (Int32, @source.Span) raise Halt {
  let start = self.cursor
  let store = self.name_store()
  let scalar_start = store.scalars.length()
  let mut hash = 14695981039346656037UL
  let mut count = 0
  while self.peek() != 62 {
    if self.peek() < 0 {
      self.stop(InvalidName, start, self.cursor)
    }
    let character_start = self.cursor
    let scalar = if self.peek() == 92 {
      if self.ascii_at(self.cursor + 1) != 117 {
        self.stop(
          InvalidName,
          character_start,
          (character_start + 1).min(self.raw.length()),
        )
      }
      let value = self.escape(false, true) catch {
        Stop(Invalid, InvalidEscape, span) =>
          raise Stop(Invalid, InvalidName, span)
        other => raise other
      }
      value.value.reinterpret_as_uint()
    } else {
      self.name_scalar()
    }
    let valid = if count == 0 {
      @lexer.identifier_start(scalar)
    } else {
      @lexer.identifier_continue(scalar)
    }
    if !valid {
      self.stop(InvalidName, character_start, self.cursor)
    }
    self.charge(1)
    store.reserve(self, 1)
    store.scalars.push(scalar)
    hash = (hash ^ scalar.to_uint64()) * 1099511628211UL
    count += 1
  }
  let end = self.cursor
  if count == 0 {
    self.stop(InvalidName, start, end)
  }
  ignore(self.read())
  let id = store.intern(self, scalar_start, hash)
  (id, { start, end, })
}
