///|
#valtype
priv struct GroupFrame {
  start : Int32
  quantifiable : Bool
  parent_path : Int32
  body_owner : Int32
}

///|
fn Engine::class_atom(self : Engine) -> Character raise Halt {
  if self.peek() == 92 {
    self.escape(true, self.input.mode() != Legacy)
  } else {
    Character::scalar(self.read())
  }
}

///|
fn Engine::character_class(self : Engine) -> Unit raise Halt {
  let start = self.cursor
  if self.input.mode() == UnicodeSets {
    ignore(self.unicode_class())
    return
  }
  self.enter()
  ignore(self.read()) // [
  if self.peek() == 94 {
    ignore(self.read())
  }
  for ;; {
    let next = self.peek()
    if next < 0 {
      self.stop(UnterminatedClass, start, self.cursor)
    }
    if next == 93 {
      ignore(self.read())
      self.leave()
      return
    }
    let atom_start = if self.pending >= 0 {
      self.pending_start
    } else {
      self.cursor
    }
    let left = self.class_atom()
    if self.peek() == 45 {
      ignore(self.read())
      if self.peek() == 93 {
        continue
      }
      if self.peek() < 0 {
        self.stop(UnterminatedClass, start, self.cursor)
      }
      let right = self.class_atom()
      if left.is_set || right.is_set {
        if self.input.mode() != Legacy {
          self.stop(InvalidRange, atom_start, self.cursor)
        }
      } else if left.value > right.value {
        self.stop(InvalidRange, atom_start, self.cursor)
      }
    }
  }
}

///|
fn Engine::grammar(self : Engine) -> Unit raise Halt {
  let frames : Array[GroupFrame] = []
  let mut quantifiable = false
  while self.cursor < self.raw.length() || self.pending >= 0 {
    let start = self.cursor
    match self.peek() {
      40 => {
        self.enter()
        ignore(self.read())
        let mut group_quantifiable = true
        if self.peek() == 63 {
          ignore(self.read())
          match self.peek() {
            58 => ignore(self.read())
            61 | 33 => {
              ignore(self.read())
              group_quantifiable = self.input.mode() == Legacy
            }
            60 => {
              ignore(self.read())
              if self.peek() is (61 | 33) {
                ignore(self.read())
                group_quantifiable = false
              } else {
                let (name, span) = self.group_name()
                self
                .name_store()
                .register_capture(self, name, span, self.current_path)
              }
            }
            105 | 109 | 115 | 45 => self.modifiers(start)
            _ => self.stop(InvalidGroup, start, self.cursor)
          }
        }
        let parent_path = self.current_path
        let body_owner = if self.has_names {
          let owner = self.next_owner
          self.next_owner += 1
          self.current_path = self
            .name_store()
            .alternative(self, owner, parent_path, 0)
          owner
        } else {
          -1
        }
        frames.push({
          start,
          quantifiable: group_quantifiable,
          parent_path,
          body_owner,
        })
        quantifiable = false
      }
      41 => {
        if frames.is_empty() {
          self.stop(UnexpectedCharacter, start, start + 1)
        }
        ignore(self.read())
        let frame = frames.pop().unwrap()
        self.leave()
        quantifiable = frame.quantifiable
        if self.has_names {
          self.current_path = frame.parent_path
        }
      }
      124 => {
        ignore(self.read())
        if self.has_names {
          let store = self.name_store()
          let current = store.alternatives[self.current_path]
          let owner = if frames.is_empty() {
            0
          } else {
            frames[frames.length() - 1].body_owner
          }
          self.current_path = store.alternative(
            self,
            owner,
            current.parent,
            current.branch + 1,
          )
        }
        quantifiable = false
      }
      94 | 36 => {
        ignore(self.read())
        quantifiable = false
      }
      92 =>
        if self.ascii_at(start + 1) is (98 | 66) {
          self.consume(2)
          quantifiable = false
        } else {
          ignore(self.escape(false, self.input.mode() != Legacy))
          quantifiable = true
        }
      91 => {
        self.character_class()
        quantifiable = true
      }
      42 | 43 | 63 | 123 =>
        if self.quantifier() {
          if !quantifiable {
            self.stop(NothingToRepeat, start, self.cursor)
          }
          quantifiable = false
        } else {
          ignore(self.read())
          quantifiable = true
        }
      93 | 125 if self.input.mode() != Legacy =>
        self.stop(UnexpectedCharacter, start, start + 1)
      _ => {
        ignore(self.read())
        quantifiable = true
      }
    }
  }
  if !frames.is_empty() {
    self.stop(UnterminatedGroup, frames[frames.length() - 1].start, self.cursor)
  }
}

///|
/// Validate native source grammar with explicit finite resource limits.
///
/// Source UTF-8 and capture registration run before grammar; legacy reads UTF-16
/// units, u/v read code points. No pattern String, per-character AST or matching
/// engine is constructed. Negative limits raise InvalidLimits; exhaustion returns
/// Limited with successful work preserved. Named groups/references and modifiers
/// and exact Unicode property aliases are checked, including v nested classes,
/// string properties, q disjunctions and MayContainStrings early errors.
/// max_scratch bounds logical active frames and live name/partition/scalar/map
/// entries. Its native maximum/default is 268435455; parser callers pass their
/// remaining shared scratch limit. Empty buffers and allocator capacity are separate.
///
/// ```mbt check
/// test {
///   let source = @source.SourceText(
///     b"(?:a|b){2,4}?",
///     file_id=@source.FileId::from_index(0).unwrap(),
///   )
///   let input = @regexp.RegExpInput(
///     source,
///     { start: 0, end: source.length(), },
///     flags=32U,
///   )
///   let result = @regexp.validate(
///     input,
///     max_work=10000,
///     max_depth=64,
///     max_captures=64,
///   )
///   assert_eq(result.status(), @regexp.RegExpStatus::Valid)
///   assert_eq(result.peak_depth(), 1)
/// }
/// ```
pub fn validate(
  input : RegExpInput,
  max_work~ : Int32,
  max_depth~ : Int32,
  max_captures~ : Int32,
  max_scratch~ : Int32 = 0x0fffffff,
) -> RegExpValidation raise RegExpInputError {
  let budget = @regexpbudget.Budget::new(
    max_work,
    max_depth,
    max_captures,
    max_scratch~,
  ) catch {
    _ => raise RegExpInputError::InvalidLimits
  }
  let engine : Engine = {
    input,
    raw: input.raw(),
    budget,
    cursor: 0,
    pending: -1,
    pending_start: 0,
    has_names: false,
    peak: 0,
    names: None,
    current_path: -1,
    next_owner: 1,
  }
  let issues : Array[RegExpDiagnostic] = []
  let status = try {
    engine.prepass()
    if engine.has_names {
      ignore(engine.name_store())
    }
    engine.grammar()
    if engine.names is Some(store) {
      store.finish(engine)
    }
    Valid
  } catch {
    Stop(status, code, span) => {
      issues.push({ code, span, })
      status
    }
  }
  {
    original: input,
    decision: status,
    issues,
    consumed_work: engine.budget.used,
    counted_captures: engine.budget.captures,
    deepest_frame: engine.peak,
  }
}
