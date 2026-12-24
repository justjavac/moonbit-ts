///|
/// Check deterministic scan equivalence, forward progress and owning subview bounds.
pub fn verify_raw(
  bytes : BytesView,
  seed : UInt32,
  bulk~ : @lexer.BulkPolicy = Scalar,
) -> Failure? {
  let buffer = @buffer.Buffer()
  buffer.write_bytesview(b"ignored:")
  buffer.write_bytesview(bytes)
  buffer.write_bytesview(b":ignored")
  let owner = buffer.to_bytes()
  let source = @source.SourceText(
    owner[8:8 + bytes.length()],
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let goals : Array[@lexer.LexicalGoal] = [
    Div,
    RegExp,
    TemplateTail,
    RegExpOrTemplateTail,
    JsxTag,
    JsxText,
    JsxAttribute,
  ]
  let random : Random = { state: seed, }
  let direct = @lexer.Scanner(source, tokens=true, html_comments=true)
  let trace : Array[Expected] = []
  let mut finished = false
  for _ in 0..<=bytes.length() {
    let goal = goals[random.choose(goals.length())]
    let before = direct.position()
    let token = direct.next(goal~)
    if !token.is_valid(source) ||
      token.span.start < before ||
      (token.kind != Eof && direct.position() <= before) {
      return Some({
        check: "progress-or-bounds",
        detail: token_json(token).stringify(),
      })
    }
    trace.push({ token, goal, value: None, })
    if token.kind == Eof {
      finished = true
      break
    }
  }
  if !finished {
    return Some({ check: "budget", detail: "more tokens than bytes + EOF", })
  }
  for diagnostic in direct.diagnostics() {
    if !diagnostic.span.is_valid() || diagnostic.span.end > source.length() {
      return Some({
        check: "diagnostic-bounds",
        detail: "\{Repr(diagnostic.span)}",
      })
    }
  }
  let keep_comments = (seed & 2U) == 0U
  let keep_tokens = (seed & 1U) == 0U
  let replay = @lexer.Scanner(
    source,
    comments=if keep_comments { Collect } else { Skip },
    tokens=keep_tokens,
    html_comments=true,
    bulk~,
  )
  try {
    let outer = replay.checkpoint()
    for index, item in trace {
      let checkpoint = replay.checkpoint()
      let position = replay.position()
      let peek = replay.peek(goal=item.goal)
      if replay.position() != position ||
        replay.peek() != peek ||
        peek != item.token {
        return Some({ check: "pending-peek", detail: "token \{index}", })
      }
      ignore(replay.peek(goal=goals[(index + 1) % goals.length()]))
      let restored = replay.peek(goal=item.goal)
      if restored != item.token {
        return Some({
          check: "goal-roundtrip",
          detail: "token \{index}, expected \{token_json(item.token).stringify()}, actual \{token_json(restored).stringify()}",
        })
      }
      replay.rewind(checkpoint)
      if replay.next(goal=item.goal) != item.token {
        return Some({ check: "checkpoint-replay", detail: "token \{index}", })
      }
    }
    if replay.diagnostics().map(d => (d.code.id(), d.span)) !=
      direct.diagnostics().map(d => (d.code.id(), d.span)) {
      return Some({ check: "diagnostic-replay", detail: "tables differ", })
    }
    if replay.comments() != (if keep_comments { direct.comments() } else { [] }) {
      return Some({ check: "comment-retention", detail: "tables differ", })
    }
    if replay.tokens() !=
      (if keep_tokens { trace.map(item => item.token)[:] } else { [] }) {
      return Some({ check: "token-retention", detail: "tables differ", })
    }
    for _ in 0..<3 {
      if replay.peek().kind != Eof || replay.next().kind != Eof {
        return Some({
          check: "stable-eof",
          detail: "EOF repeated inconsistently",
        })
      }
    }
    replay.rewind(outer)
    if replay.position() != 0 ||
      replay.tokens().length() != 0 ||
      replay.comments().length() != 0 ||
      replay.diagnostics().length() != 0 {
      return Some({
        check: "outer-rewind",
        detail: "original prefix not restored",
      })
    }
    for item in trace {
      if replay.next(goal=item.goal) != item.token {
        return Some({
          check: "full-replay",
          detail: "token differs after outer rewind",
        })
      }
    }
  } catch {
    _ =>
      return Some({
        check: "checkpoint-error",
        detail: "valid transaction rejected",
      })
  }
  None
}
