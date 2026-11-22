///|
fn checkpoint_scan(scanner : @lexer.Scanner) -> Array[@lexer.Token] {
  let tokens : Array[@lexer.Token] = []
  for ;; {
    let token = scanner.next()
    tokens.push(token)
    if token.kind == Eof {
      break
    }
  }
  tokens
}

///|
test "checkpoint restores sequence spans flags comments diagnostics and EOF for every retention policy" {
  for comments in [@lexer.CommentPolicy::Collect, Skip] {
    for tokens in [false, true] {
      let scanner = @lexer.Scanner(
        input(b"/*\xff*/\nconst \xe4\xb8\xad='\\uD800';\n"),
        comments~,
        tokens~,
      )
      let checkpoint = scanner.checkpoint()
      let first = checkpoint_scan(scanner)
      let comment_values = scanner.comments().to_owned()
      let diagnostics = scanner.diagnostics().map(d => (d.code.id(), d.span))
      assert_eq(scanner.diagnostics().length(), 1)
      assert_true(
        scanner.tokens().length() == (if tokens { first.length() } else { 0 }),
      )
      scanner.rewind(checkpoint)
      assert_eq(scanner.position(), 0)
      assert_eq(scanner.tokens().length(), 0)
      assert_eq(scanner.comments().length(), 0)
      assert_eq(scanner.diagnostics().length(), 0)
      assert_eq(checkpoint_scan(scanner), first)
      assert_eq(scanner.comments(), comment_values[:])
      assert_eq(
        scanner.diagnostics().map(d => (d.code.id(), d.span)),
        diagnostics,
      )
      assert_eq(scanner.next(), first[first.length() - 1])
      assert_eq(
        scanner.tokens().length(),
        if tokens {
          first.length()
        } else {
          0
        },
      )
      try scanner.rewind(checkpoint) catch {
        @lexer.CheckpointError::Expired => ()
        _ => fail("wrong consumed checkpoint error")
      } noraise {
        _ => fail("rewind reused a consumed handle")
      }
    }
  }
}

///|
test "nested rewind retains outer handles and rejects discarded future identities" {
  let scanner = @lexer.Scanner(input(b"a b c"), tokens=true)
  let outer = scanner.checkpoint()
  assert_eq(scanner.next().kind, Identifier)
  let inner = scanner.checkpoint()
  assert_eq(scanner.next().kind, Identifier)
  scanner.rewind(inner)
  let replacement = scanner.checkpoint()
  try scanner.commit(inner) catch {
    @lexer.CheckpointError::Expired => ()
    _ => fail("wrong stale checkpoint error")
  } noraise {
    _ => fail("reused stack depth accepted an old nonce")
  }
  scanner.rewind(outer)
  assert_eq(scanner.position(), 0)
  try scanner.rewind(replacement) catch {
    @lexer.CheckpointError::Expired => ()
    _ => fail("wrong discarded descendant error")
  } noraise {
    _ => fail("future checkpoint survived outer rewind")
  }
  let outer = scanner.checkpoint()
  let inner = scanner.checkpoint()
  try scanner.commit(outer) catch {
    @lexer.CheckpointError::NotLatest => ()
    _ => fail("wrong commit ordering error")
  } noraise {
    _ => fail("out-of-order commit was accepted")
  }
  scanner.commit(inner)
  scanner.rewind(outer)
}

///|
test "checkpoint restores pending goal and token tables without duplicating scanned trivia" {
  let scanner = @lexer.Scanner(
    input(b"/*prefix*/\n/a/g /*tail*/ let y=1;"),
    tokens=true,
  )
  let pending = scanner.peek(goal=RegExp)
  let checkpoint = scanner.checkpoint()
  assert_eq(scanner.next(), pending)
  ignore(checkpoint_scan(scanner))
  assert_eq(scanner.comments().length(), 2)
  scanner.rewind(checkpoint)
  assert_eq(scanner.position(), 0)
  assert_eq(scanner.peek(), pending)
  assert_eq(scanner.tokens().length(), 1)
  assert_eq(scanner.comments().length(), 1)
  assert_eq(scanner.next(), pending)
  assert_eq(scanner.next().kind, KwLet)
  assert_eq(scanner.comments().length(), 2)
  let template = @lexer.Scanner(input(b"`a${x}b${y}c`"))
  assert_eq(template.next().kind, TemplateHead)
  assert_eq(template.next().kind, Identifier)
  let middle = template.peek(goal=TemplateTail)
  let checkpoint = template.checkpoint()
  assert_eq(template.next(), middle)
  assert_eq(template.next().kind, Identifier)
  assert_eq(template.next(goal=TemplateTail).kind, TemplateTail)
  template.rewind(checkpoint)
  assert_eq(template.peek(), middle)
  assert_eq(template.next(), middle)
}

///|
test "foreign scanner same source and active-depth limits fail without altering valid handles" {
  let source = input(b"x")
  let first = @lexer.Scanner(source, max_checkpoints=1)
  let second = @lexer.Scanner(source)
  let checkpoint = first.checkpoint()
  try second.rewind(checkpoint) catch {
    @lexer.CheckpointError::ForeignScanner => ()
    _ => fail("wrong foreign identity error")
  } noraise {
    _ => fail("same source bypassed scanner ownership")
  }
  assert_eq(second.position(), 0)
  try first.checkpoint() catch {
    @lexer.CheckpointError::LimitExceeded => ()
    _ => fail("wrong checkpoint depth error")
  } noraise {
    _ => fail("active depth budget was ignored")
  }
  first.rewind(checkpoint)
  let replacement = first.checkpoint()
  first.commit(replacement)
  let disabled = @lexer.Scanner(source, max_checkpoints=0)
  try disabled.checkpoint() catch {
    @lexer.CheckpointError::LimitExceeded => ()
    _ => fail("wrong disabled budget error")
  } noraise {
    _ => fail("zero checkpoint budget was accepted")
  }
}

///|
test "rescan expires overwritten snapshots but preserves earlier immutable prefixes" {
  let scanner = @lexer.Scanner(input(b"/*\xff*/\n/x/gg"), tokens=true)
  let before = scanner.checkpoint()
  let slash = scanner.peek()
  let raw_view = scanner.source().slice(slash.span).unwrap()
  let after = scanner.checkpoint()
  assert_eq(scanner.peek(goal=RegExp).kind, Unknown)
  assert_eq(scanner.diagnostics().length(), 2)
  try scanner.rewind(after) catch {
    @lexer.CheckpointError::Expired => ()
    _ => fail("wrong overwritten prefix error")
  } noraise {
    _ => fail("rescan restored an overwritten token prefix")
  }
  scanner.rewind(before)
  assert_eq(scanner.position(), 0)
  assert_eq(scanner.comments().length(), 0)
  assert_eq(scanner.diagnostics().length(), 0)
  assert_eq(raw_view, b"/"[:])
  assert_eq(scanner.peek(), slash)
  let text = @lexer.Scanner(input(b"\n "), tokens=true)
  let before = text.checkpoint()
  assert_eq(text.peek().kind, Eof)
  let after = text.checkpoint()
  assert_eq(text.peek(goal=JsxText).kind, JsxText)
  try text.rewind(after) catch {
    @lexer.CheckpointError::Expired => ()
    _ => fail("wrong EOF prefix invalidation")
  } noraise {
    _ => fail("EOF trivia rescan kept a future snapshot")
  }
  text.rewind(before)
  assert_eq(text.next(goal=JsxText).kind, JsxText)
  assert_eq(text.next().kind, Eof)
  assert_eq(text.tokens().length(), 2)
}

///|
test "checkpoint keeps pending EOF stable and discarded future nonces cannot become valid again" {
  let scanner = @lexer.Scanner(input(b"a b"), tokens=true)
  let outer = scanner.checkpoint()
  ignore(scanner.next())
  let future = scanner.checkpoint()
  ignore(scanner.next())
  scanner.rewind(outer)
  let new_outer = scanner.checkpoint()
  ignore(scanner.next())
  let new_inner = scanner.checkpoint()
  ignore(scanner.next())
  let position = scanner.position()
  try scanner.rewind(future) catch {
    @lexer.CheckpointError::Expired => ()
    _ => fail("wrong ABA identity error")
  } noraise {
    _ => fail("discarded future snapshot reused a stack slot")
  }
  assert_eq(scanner.position(), position)
  scanner.commit(new_inner)
  scanner.commit(new_outer)
  let eof = scanner.peek()
  let checkpoint = scanner.checkpoint()
  assert_eq(scanner.next(), eof)
  assert_eq(scanner.next(), eof)
  scanner.rewind(checkpoint)
  assert_eq(scanner.peek(), eof)
  assert_eq(scanner.next(), eof)
  assert_eq(scanner.tokens().length(), 3)
}

///|
test "rewind restores every lexical goal and rescan bases after unrelated future scanning" {
  let cases : Array[(Bytes, @lexer.LexicalGoal)] = [
    (b"/*prefix*/\nlet x=1;", Div),
    (b"/*prefix*/\n/[a/b]/gu x", RegExp),
    (b"}a${x}", TemplateTail),
    (b"}a` x", RegExpOrTemplateTail),
    (b"\nA-x='&amp;'/>", JsxTag),
    (b"\n\"\\n&amp;\" x", JsxAttribute),
    (b"\n /*prefix*/&amp; <x>", JsxText),
  ]
  for (bytes, goal) in cases {
    let scanner = @lexer.Scanner(input(bytes), tokens=true)
    let outer = scanner.checkpoint()
    let token = scanner.peek(goal~)
    let pending = scanner.checkpoint()
    let comments = scanner.comments().to_owned()
    let diagnostics = scanner.diagnostics().map(d => (d.code.id(), d.span))
    assert_eq(scanner.next(), token)
    ignore(checkpoint_scan(scanner))
    scanner.rewind(pending)
    assert_eq(scanner.position(), 0)
    assert_eq(scanner.peek(), token)
    assert_eq(scanner.tokens(), [token])
    assert_eq(scanner.comments(), comments[:])
    assert_eq(
      scanner.diagnostics().map(d => (d.code.id(), d.span)),
      diagnostics,
    )
    let changed = scanner.peek(goal=Div)
    let reference = @lexer.Scanner(input(bytes), tokens=true)
    assert_eq(changed, reference.peek())
    assert_eq(scanner.comments(), reference.comments())
    assert_eq(
      scanner.diagnostics().map(d => (d.code.id(), d.span)),
      reference.diagnostics().map(d => (d.code.id(), d.span)),
    )
    scanner.rewind(outer)
    assert_eq(scanner.next(goal~), token)
  }
}

///|
test "rewind restores line-start HTML replay and owning decoded values survive discarded tables" {
  let scanner = @lexer.Scanner(
    input(b"\n --> comment\nx"),
    html_comments=true,
    tokens=true,
  )
  let pending = scanner.peek(goal=JsxTag)
  let checkpoint = scanner.checkpoint()
  ignore(checkpoint_scan(scanner))
  scanner.rewind(checkpoint)
  assert_eq(scanner.peek(), pending)
  assert_eq(scanner.peek(goal=Div).kind, Identifier)
  assert_eq(scanner.comments().length(), 1)
  assert_eq(scanner.comments()[0].span, { start: 2, end: 13, })
  let values = @lexer.Scanner(input(b"'\\uD800' /*future*/ x"), tokens=true)
  let checkpoint = values.checkpoint()
  let literal = values.next()
  let raw = values.source().slice(literal.span).unwrap()
  let cooked = literal.string_text(values.source()).units()
  ignore(checkpoint_scan(values))
  values.rewind(checkpoint)
  assert_eq(values.tokens().length(), 0)
  assert_eq(values.comments().length(), 0)
  assert_eq(raw, b"'\\uD800'"[:])
  assert_eq(cooked, [0xd800])
  assert_eq(values.next(), literal)
}
