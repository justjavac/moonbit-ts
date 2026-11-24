///|
test "current token checkpoints restore consumed regexp and template delimiters with every collector policy" {
  let mut policies = 0
  for
    bytes in [
      b"/*lead*/\n/x/g tail", b"/*lead*/\n/=a/ tail", b"/*lead*/\n}tail` next",
    ] {
    for comments in [@lexer.CommentPolicy::Collect, Skip] {
      for tokens in [false, true] {
        let scanner = @lexer.Scanner(input(bytes), comments~, tokens~)
        let current = scanner.next()
        let old_tokens = scanner.tokens().to_owned()
        let old_comments = scanner.comments().to_owned()
        let old_diagnostics = scanner.diagnostics().length()
        let position = scanner.position()
        let outer = scanner.checkpoint_current(current)
        let inner = scanner.checkpoint_current(current)
        let changed = if current.kind == RightBrace {
          scanner.rescan_template(current).unwrap()
        } else {
          scanner.rescan_regexp(current).unwrap()
        }
        assert_true(changed.span.end > current.span.end)
        scanner.commit(inner)
        ignore(checkpoint_scan(scanner))
        scanner.preflight_checkpoint(outer, latest=true)
        scanner.rewind(outer)
        assert_eq(scanner.position(), position)
        assert_eq(scanner.current_goal(), @lexer.LexicalGoal::Div)
        assert_eq(scanner.tokens(), old_tokens[:])
        assert_eq(scanner.comments(), old_comments[:])
        assert_eq(scanner.diagnostics().length(), old_diagnostics)
        let again = if current.kind == RightBrace {
          scanner.rescan_template(current).unwrap()
        } else {
          scanner.rescan_regexp(current).unwrap()
        }
        assert_eq(again, changed)
        policies += 1
      }
    }
  }
  assert_eq(policies, 12)
  println(
    "current-token-checkpoints sources=3 collector-policies=12 restored-token-slots=12",
  )
}

///|
test "ordinary invalidated ancestors discard protected descendants and current snapshots keep newer ordinary rules" {
  let scanner = @lexer.Scanner(input(b"/x/"), tokens=true)
  let before = scanner.checkpoint()
  let slash = scanner.next()
  let ordinary = scanner.checkpoint()
  let retained = scanner.checkpoint_current(slash)
  ignore(scanner.rescan_regexp(slash).unwrap())
  for checkpoint in [ordinary, retained] {
    try scanner.preflight_checkpoint(checkpoint) catch {
      @lexer.CheckpointError::Expired => ()
      _ => fail("wrong invalid ancestor error")
    } noraise {
      _ => fail("current snapshot survived an invalid ordinary ancestor")
    }
  }
  scanner.rewind(before)
  let slash = scanner.next()
  let retained = scanner.checkpoint_current(slash)
  let ordinary = scanner.checkpoint()
  let regexp = scanner.rescan_regexp(slash).unwrap()
  try scanner.preflight_checkpoint(ordinary) catch {
    @lexer.CheckpointError::Expired => ()
    _ => fail("wrong ordinary descendant error")
  } noraise {
    _ => fail("ordinary overwritten descendant survived")
  }
  scanner.preflight_checkpoint(retained, latest=true)
  scanner.commit(retained)
  assert_eq(scanner.tokens(), [regexp][:])
  println(
    "current-token-checkpoint ancestor-invalidations=2 descendant-invalidations=1",
  )
}

///|
test "current token checkpoints preserve ownership depth nonce and stale-token fallback" {
  let source = input(b"/x/")
  let scanner = @lexer.Scanner(source, tokens=true, max_checkpoints=1)
  let current = scanner.next()
  let checkpoint = scanner.checkpoint_current(current)
  try scanner.checkpoint_current(current) catch {
    @lexer.CheckpointError::LimitExceeded => ()
    _ => fail("wrong current checkpoint limit")
  } noraise {
    _ => fail("current checkpoint ignored depth budget")
  }
  let foreign = @lexer.Scanner(source)
  try foreign.rewind(checkpoint) catch {
    @lexer.CheckpointError::ForeignScanner => ()
    _ => fail("wrong current checkpoint owner")
  } noraise {
    _ => fail("same source bypassed current checkpoint owner")
  }
  scanner.rewind(checkpoint)
  let wrong : @lexer.Token = {
    ..current,
    flags: current.flags | @lexer.HAS_ESCAPE,
  }
  let fallback = scanner.checkpoint_current(wrong)
  ignore(scanner.rescan_regexp(current).unwrap())
  try scanner.rewind(fallback) catch {
    @lexer.CheckpointError::Expired => ()
    _ => fail("wrong stale token fallback")
  } noraise {
    _ => fail("stale token changed ordinary prefix rules")
  }
  println(
    "current-token-checkpoint checked-owner=1 checked-depth=1 stale-fallback=1",
  )
}
