///|
#derive(Debug, Eq)
pub(all) enum Capacity {
  Dynamic
  Hint
  Exact
}

///|
#derive(Debug, Eq)
pub(all) enum Access {
  Next
  Peek
  Rescan
}

///|
/// An inline timed result retains the real scanner until observation ends.
#valtype
pub(all) struct Output {
  scanner : @native.Scanner
  checksum : UInt64
  count : Int32
}

///|
fn Fixture::scanner(
  self : Fixture,
  bulk : @native.BulkPolicy,
  tokens : Bool,
  comments : @native.CommentPolicy,
  capacity : Capacity,
) -> @native.Scanner {
  let token_capacity = match capacity {
    Dynamic => 0
    Hint => Int32::max(8, self.source.length() / 8)
    Exact => self.tokens.length()
  }
  let comment_capacity = match capacity {
    Dynamic => 0
    Hint => self.source.length() / 1024
    Exact => self.comments.length()
  }
  @native.Scanner(
    self.source,
    bulk~,
    tokens~,
    comments~,
    token_capacity~,
    comment_capacity~,
  )
}

///|
fn consume(
  scanner : @native.Scanner,
  goal : @native.LexicalGoal,
  access : Access,
) -> @native.Token {
  match access {
    Next => scanner.next(goal~)
    Peek => {
      ignore(scanner.peek(goal~))
      scanner.next()
    }
    Rescan => {
      ignore(scanner.peek(goal=Div))
      scanner.next(goal~)
    }
  }
}

///|
/// Scan all planned tokens; source loading and goal construction stay outside this operation.
pub fn run(
  fixture : Fixture,
  bulk~ : @native.BulkPolicy = Scalar,
  tokens~ : Bool = false,
  comments~ : @native.CommentPolicy = Collect,
  capacity~ : Capacity = Dynamic,
  access~ : Access = Next,
) -> Output {
  let scanner = fixture.scanner(bulk, tokens, comments, capacity)
  let mut checksum = 0UL
  for goal in fixture.goals {
    checksum = token_hash(checksum, consume(scanner, goal, access))
  }
  for comment in scanner.comments() {
    checksum = comment_hash(checksum, comment)
  }
  { scanner, checksum, count: fixture.goals.length(), }
}

///|
/// Verify full token results and retained tables without delaying core work into the observer.
pub fn verify(
  fixture : Fixture,
  output : Output,
  tokens : Bool,
  comments : @native.CommentPolicy,
) -> Unit raise {
  assert_eq(output.scanner.position(), fixture.source.length())
  assert_eq(output.scanner.diagnostics().length(), 0)
  assert_eq(output.count, fixture.tokens.length())
  assert_eq(
    output.checksum,
    if comments == Collect {
      fixture.full_checksum
    } else {
      fixture.token_checksum
    },
  )
  if tokens {
    assert_eq(output.scanner.tokens(), fixture.tokens[:])
  } else {
    assert_eq(output.scanner.tokens().length(), 0)
  }
  if comments == Collect {
    assert_eq(output.scanner.comments(), fixture.comments[:])
  } else {
    assert_eq(output.scanner.comments().length(), 0)
  }
}

///|
#derive(ToJson)
pub(all) struct Profile {
  token_count : Int32
  comment_count : Int32
  token_capacity : Int32
  comment_capacity : Int32
  diagnostic_capacity : Int32
  token_growths : Int32
  comment_growths : Int32
  modeled_token_copy_bytes : UInt64
  modeled_comment_copy_bytes : UInt64
  simd_prepared_bytes : Int32
}

///|
/// Observe buffer-capacity changes in a separate untimed full scan.
pub fn profile(
  fixture : Fixture,
  bulk : @native.BulkPolicy,
  tokens : Bool,
  comments : @native.CommentPolicy,
  capacity : Capacity,
) -> Profile {
  let scanner = fixture.scanner(bulk, tokens, comments, capacity)
  let mut token_capacity = scanner.token_capacity()
  let mut comment_capacity = scanner.comment_capacity()
  let mut token_growths = 0
  let mut comment_growths = 0
  let mut token_copy = 0UL
  let mut comment_copy = 0UL
  for goal in fixture.goals {
    ignore(scanner.next(goal~))
    let next_tokens = scanner.token_capacity()
    let next_comments = scanner.comment_capacity()
    if next_tokens != token_capacity {
      token_growths += 1
      token_copy += token_capacity.to_uint64() * 16UL
      token_capacity = next_tokens
    }
    if next_comments != comment_capacity {
      comment_growths += 1
      comment_copy += comment_capacity.to_uint64() * 12UL
      comment_capacity = next_comments
    }
  }
  {
    token_count: scanner.tokens().length(),
    comment_count: scanner.comments().length(),
    token_capacity,
    comment_capacity,
    diagnostic_capacity: scanner.diagnostic_capacity(),
    token_growths,
    comment_growths,
    modeled_token_copy_bytes: token_copy,
    modeled_comment_copy_bytes: comment_copy,
    simd_prepared_bytes: scanner.simd_prepared_bytes(),
  }
}
