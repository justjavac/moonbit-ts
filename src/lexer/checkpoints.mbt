///|
/// Inline active-handle identity and its immutable-prefix frontier.
#valtype
priv struct CheckpointMark {
  nonce : UInt64
  cursor : Int32
  rescan_start : Int32
}

///|
/// Complete mutable lexical state and table lengths, with fixed options owner-bound.
#valtype
priv struct ScannerState {
  cursor : Int32
  emitted_eof : Bool
  eof_flags : UInt32
  line_start : Bool
  has_peek : Bool
  peek_position : Int32
  peek_token : Token
  last_diagnostics : Int32
  last_tokens : Int32
  last_goal : LexicalGoal
  last_start : Int32
  last_comments : Int32
  last_trivia_diagnostics : Int32
  last_line_start : Bool
  tokens : Int32
  comments : Int32
  diagnostics : Int32
}

///|
/// Owning inline single-use lexical checkpoint; construction is private.
///
/// A checkpoint retains its scanner/source, not copies of token/text tables.
/// rewind consumes this handle and all younger handles; commit requires the most
/// recent handle. Rescan invalidates checkpoints beyond its raw prefix frontier.
#valtype
#warnings("-pub_struct_all_private")
pub struct Checkpoint {
  priv owner : Scanner
  priv nonce : UInt64
  priv depth : Int32
  priv state : ScannerState
}

///|
/// Checked checkpoint misuse and configured active-depth limits.
#derive(Debug, Eq)
pub(all) suberror CheckpointError {
  ForeignScanner
  Expired
  NotLatest
  LimitExceeded
}

///|
/// Capture lexical state without copying retained tables.
fn Scanner::save_state(self : Scanner) -> ScannerState {
  {
    cursor: self.cursor,
    emitted_eof: self.emitted_eof,
    eof_flags: self.eof_flags,
    line_start: self.line_start,
    has_peek: self.has_peek,
    peek_position: self.peek_position,
    peek_token: self.peek_token,
    last_diagnostics: self.last_diagnostics,
    last_tokens: self.last_tokens,
    last_goal: self.last_goal,
    last_start: self.last_start,
    last_comments: self.last_comments,
    last_trivia_diagnostics: self.last_trivia_diagnostics,
    last_line_start: self.last_line_start,
    tokens: self.tokens.length(),
    comments: self.comments.length(),
    diagnostics: self.diagnostics.length(),
  }
}

///|
/// Begin a bounded nested transaction; allocate the marker buffer only on first use.
fn Scanner::begin_checkpoint(
  self : Scanner,
  rescan_start : Int32,
) -> Checkpoint raise CheckpointError {
  if self.max_checkpoints <= 0 || self.checkpoint_nonce == 0xffffffffffffffffUL {
    raise LimitExceeded
  }
  let active = match self.active_checkpoints {
    Some(active) => active
    None => {
      let active : Array[CheckpointMark] = []
      self.active_checkpoints = Some(active)
      active
    }
  }
  if active.length() >= self.max_checkpoints {
    raise LimitExceeded
  }
  self.checkpoint_nonce += 1UL
  let checkpoint : Checkpoint = {
    owner: self,
    nonce: self.checkpoint_nonce,
    depth: active.length(),
    state: self.save_state(),
  }
  active.push({ nonce: checkpoint.nonce, cursor: self.cursor, rescan_start, })
  checkpoint
}

///|
/// Begin an ordinary immutable-prefix checkpoint.
pub fn Scanner::checkpoint(self : Scanner) -> Checkpoint raise CheckpointError {
  self.begin_checkpoint(-1)
}

///|
/// Retain a consumed punctuator across a non-trivia contextual rescan.
///
/// The latest supported slash, closing brace or compound right angle and its
/// table slot are restored from the existing inline ScannerState on rewind. Earlier
/// trivia/diagnostics stay immutable. Pending, stale or non-punctuator values
/// use the ordinary checkpoint contract; trivia replay still invalidates the
/// overwritten prefix. No token/comment/diagnostic table is copied.
///
/// ```mbt check
/// test {
///   let source = @source.SourceText(
///     b"/x/;",
///     file_id=@source.FileId::from_index(0).unwrap(),
///   )
///   let scanner = @lexer.Scanner(source, tokens=true)
///   let slash = scanner.next()
///   let checkpoint = scanner.checkpoint_current(slash)
///   ignore(scanner.rescan_regexp(slash))
///   scanner.rewind(checkpoint)
///   assert_eq(scanner.tokens(), [slash][:])
/// }
/// ```
pub fn Scanner::checkpoint_current(
  self : Scanner,
  current : Token,
) -> Checkpoint raise CheckpointError {
  let rescan_start = if !self.has_peek &&
    self.last_goal is (Div | RegExp | TemplateTail | RegExpOrTemplateTail) &&
    (
      current.kind is (Slash | SlashEquals | RightBrace) ||
      (
        self.last_goal == Div &&
        (current.kind == ShiftLeft || current.kind.can_split_type_close())
      )
    ) &&
    current == self.peek_token &&
    self.cursor == current.span.end &&
    self.diagnostics.length() == self.last_diagnostics {
    current.span.start
  } else {
    -1
  }
  self.begin_checkpoint(rescan_start)
}

///|
/// Validate ownership, active identity and restorable prefix before mutation.
fn Scanner::checkpoint_stack(
  self : Scanner,
  checkpoint : Checkpoint,
) -> Array[CheckpointMark] raise CheckpointError {
  if !physical_equal(self, checkpoint.owner) {
    raise ForeignScanner
  }
  guard self.active_checkpoints is Some(active) else { raise Expired }
  if checkpoint.depth < 0 || checkpoint.depth >= active.length() {
    raise Expired
  }
  if active[checkpoint.depth].nonce != checkpoint.nonce {
    raise Expired
  }
  if checkpoint.state.tokens > self.tokens.length() ||
    checkpoint.state.comments > self.comments.length() ||
    checkpoint.state.diagnostics > self.diagnostics.length() {
    raise Expired
  }
  active
}

///|
/// Read-only handle validation for a transaction shared with AST/parser state.
///
/// Preflight every participant before consuming any handle. latest=true uses
/// the commit rule; false permits rewinding an ancestor and its younger handles.
pub fn Scanner::preflight_checkpoint(
  self : Scanner,
  checkpoint : Checkpoint,
  latest~ : Bool = false,
) -> Unit raise CheckpointError {
  let active = self.checkpoint_stack(checkpoint)
  if latest && checkpoint.depth != active.length() - 1 {
    raise NotLatest
  }
}

///|
/// Commit only the latest handle without altering current token/diagnostic tables.
pub fn Scanner::commit(
  self : Scanner,
  checkpoint : Checkpoint,
) -> Unit raise CheckpointError {
  let active = self.checkpoint_stack(checkpoint)
  if checkpoint.depth != active.length() - 1 {
    raise NotLatest
  }
  active.truncate(checkpoint.depth)
}

///|
/// Restore the entire saved state once, consuming this and all younger handles.
///
/// No scanning/decoding occurs. Discarded diagnostics release their payloads;
/// token/comment tables restore prefix lengths. Returned Token values and owning
/// source/cooked views remain usable. Copy live table views for immutable snapshots.
pub fn Scanner::rewind(
  self : Scanner,
  checkpoint : Checkpoint,
) -> Unit raise CheckpointError {
  let active = self.checkpoint_stack(checkpoint)
  let state = checkpoint.state
  let restore_current = active[checkpoint.depth].rescan_start >= 0
  active.truncate(checkpoint.depth)
  self.tokens.truncate(state.tokens)
  if restore_current && self.collect_tokens {
    self.tokens[state.tokens - 1] = state.peek_token
  }
  self.comments.truncate(state.comments)
  self.diagnostics.truncate(state.diagnostics)
  self.diagnostics.release_unused(placeholder=rescan_placeholder)
  self.cursor = state.cursor
  self.emitted_eof = state.emitted_eof
  self.eof_flags = state.eof_flags
  self.line_start = state.line_start
  self.has_peek = state.has_peek
  self.peek_position = state.peek_position
  self.peek_token = state.peek_token
  self.last_diagnostics = state.last_diagnostics
  self.last_tokens = state.last_tokens
  self.last_goal = state.last_goal
  self.last_start = state.last_start
  self.last_comments = state.last_comments
  self.last_trivia_diagnostics = state.last_trivia_diagnostics
  self.last_line_start = state.last_line_start
}

///|
/// Invalidate active snapshots whose prefix was overwritten by contextual rescan.
fn Scanner::invalidate_checkpoints(
  self : Scanner,
  start : Int32,
  replay~ : Bool = false,
) -> Unit {
  if self.active_checkpoints is Some(active) {
    let mut index = active.length()
    let mut invalid = index
    while index > 0 && active[index - 1].cursor > start {
      index -= 1
      if replay || active[index].rescan_start != start {
        invalid = index
      }
    }
    active.truncate(invalid)
  }
}
