///|
#valtype
priv struct Character {
  value : Int32
  is_set : Bool
  may_strings : Bool
}

///|
fn Character::scalar(value : Int32) -> Character {
  { value, is_set: false, may_strings: false, }
}

///|
fn Character::set(may_strings~ : Bool = false) -> Character {
  { value: 0, is_set: true, may_strings, }
}

///|
priv struct Engine {
  input : RegExpInput
  raw : BytesView
  mut budget : @regexpbudget.Budget
  mut cursor : Int32
  mut pending : Int32
  mut pending_start : Int32
  mut has_names : Bool
  mut peak : Int32
  mut names : NameStore?
  mut current_path : Int32
  mut next_owner : Int32
}

///|
fn Engine::name_store(self : Engine) -> NameStore raise Halt {
  match self.names {
    Some(store) => store
    None => {
      self.reserve_storage(1)
      let store = NameStore::new()
      self.names = Some(store)
      self.current_path = 0
      store
    }
  }
}

///|
fn Engine::span(self : Engine, start : Int32, end : Int32) -> @source.Span {
  {
    start: self.input.span().start + start,
    end: self.input.span().start + end,
  }
}

///|
fn Engine::stop(
  self : Engine,
  code : RegExpCode,
  start : Int32,
  end : Int32,
) -> Unit raise Halt {
  let status = match code {
    WorkLimit | DepthLimit | CaptureLimit | ScratchLimit => Limited
    _ => Invalid
  }
  raise Stop(status, code, self.span(start, end))
}

///|
fn Engine::charge(self : Engine, amount : Int32) -> Unit raise Halt {
  self.budget = self.budget.charge(amount) catch {
    @regexpbudget.BudgetStop::WorkLimit => {
      self.stop(WorkLimit, self.cursor, self.cursor)
      abort("unreachable budget stop")
    }
    _ => abort("invalid internal regexp charge")
  }
}

///|
fn Engine::storage_room(
  self : Engine,
  amount : Int32,
  names_live : Int32,
) -> Unit raise Halt {
  if amount < 0 ||
    amount > self.budget.max_scratch - self.budget.depth - names_live {
    self.stop(ScratchLimit, self.cursor, self.cursor)
  }
}

///|
fn Engine::reserve_storage(self : Engine, amount : Int32) -> Unit raise Halt {
  self.storage_room(
    amount,
    match self.names {
      Some(store) => store.storage_size()
      None => 0
    },
  )
}

///|
fn Engine::enter(self : Engine) -> Unit raise Halt {
  self.reserve_storage(1)
  self.budget = self.budget.enter() catch {
    @regexpbudget.BudgetStop::DepthLimit => {
      self.stop(DepthLimit, self.cursor, self.cursor)
      abort("unreachable depth stop")
    }
    @regexpbudget.BudgetStop::WorkLimit => {
      self.stop(WorkLimit, self.cursor, self.cursor)
      abort("unreachable work stop")
    }
    _ => abort("invalid internal regexp enter")
  }
  self.peak = self.peak.max(self.budget.depth)
}

///|
fn Engine::leave(self : Engine) -> Unit raise Halt {
  self.budget = self.budget.leave() catch {
    @regexpbudget.BudgetStop::WorkLimit => {
      self.stop(WorkLimit, self.cursor, self.cursor)
      abort("unreachable work stop")
    }
    _ => abort("invalid internal regexp leave")
  }
}

///|
fn Engine::ascii_at(self : Engine, offset : Int32) -> Int32 raise Halt {
  self.charge(1)
  if offset < 0 || offset >= self.raw.length() {
    -1
  } else {
    self.raw[offset].to_int()
  }
}

///|
fn Engine::peek(self : Engine) -> Int32 raise Halt {
  if self.pending >= 0 {
    self.charge(1)
    self.pending
  } else {
    self.ascii_at(self.cursor)
  }
}

///|
fn Engine::read(self : Engine) -> Int32 raise Halt {
  self.charge(1)
  if self.pending >= 0 {
    let value = self.pending
    self.pending = -1
    return value
  }
  let start = self.cursor
  if start < self.raw.length() {
    let byte = self.raw[start]
    if byte < b'\x80' {
      self.cursor = start + 1
      return byte.to_int()
    }
  }
  let rune = @source.decode_rune(self.raw, start)
  if !rune.valid {
    self.stop(InvalidUtf8, start, start + (self.raw.length() - start).min(1))
  }
  self.cursor += rune.width
  if self.input.mode() == Legacy && rune.code > 0xffffU {
    let scalar = rune.code.reinterpret_as_int() - 0x10000
    self.pending = 0xdc00 + (scalar & 0x3ff)
    self.pending_start = start
    0xd800 + (scalar >> 10)
  } else {
    rune.code.reinterpret_as_int()
  }
}

///|
// One charged source/UTF8/capture pass; source characters inside escapes/classes
// cannot register captures. Complete capture totals allow forward decimal refs.
fn Engine::prepass(self : Engine) -> Unit raise Halt {
  let mut escaped = false
  let mut class_depth = 0
  for offset = 0; offset < self.raw.length(); {
    self.cursor = offset
    self.charge(1)
    let byte = self.raw[offset]
    let (code, width) = if byte < b'\x80' {
      (byte.to_uint(), 1)
    } else {
      let rune = @source.decode_rune(self.raw, offset)
      if !rune.valid {
        self.stop(InvalidUtf8, offset, offset + 1)
      }
      if rune.code > 0xffffU && self.input.mode() == Legacy {
        self.charge(1)
      }
      (rune.code, rune.width)
    }
    if escaped {
      escaped = false
    } else if code == 92U {
      escaped = true
    } else if code == 91U &&
      (class_depth == 0 || self.input.mode() == UnicodeSets) {
      class_depth += 1
    } else if code == 93U && class_depth > 0 {
      class_depth -= 1
    } else if code == 40U && class_depth == 0 {
      let next = self.ascii_at(offset + 1)
      let named = next == 63 &&
        self.ascii_at(offset + 2) == 60 &&
        self.ascii_at(offset + 3) != 61 &&
        self.ascii_at(offset + 3) != 33
      if next != 63 || named {
        self.budget = self.budget.capture() catch {
          @regexpbudget.BudgetStop::CaptureLimit => {
            self.stop(CaptureLimit, offset, offset)
            abort("unreachable capture stop")
          }
          @regexpbudget.BudgetStop::WorkLimit => {
            self.stop(WorkLimit, offset, offset)
            abort("unreachable work stop")
          }
          _ => abort("invalid internal capture registration")
        }
        self.has_names = self.has_names || named
      }
    }
    continue offset + width
  }
  self.cursor = 0
}
