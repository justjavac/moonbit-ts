///|
/// Insert punctuation at an empty span or blank a committed token or type range.
#valtype
priv struct Patch {
  span : @source.Span
  text : Bytes
}

///|
fn point_patch(at : Int32, text : Bytes) -> Patch {
  { span: { start: at, end: at, }, text, }
}

///|
fn blank_patch(span : @source.Span) -> Patch {
  { span, text: b"", }
}

///|
fn has_line(bytes : BytesView) -> Bool {
  for i = 0; i < bytes.length(); {
    let byte = bytes[i]
    if byte < b'\x80' {
      if byte is (b'\r' | b'\n') {
        return true
      }
      continue i + 1
    }
    let rune = @source.decode_rune(bytes, i)
    if @lexer.line_terminator(rune.code) {
      return true
    }
    continue i + rune.width
  }
  false
}

///|
/// Move a delimiter before the first restricted newline in an arrow header.
fn RangePlanner::arrow_patches(
  self : RangePlanner,
  range : Erasure,
  patches : Array[Patch],
) -> Unit raise {
  let input = self.tree.source().bytes()
  let next_index = self.token_at_or_after(range.span.end)
  match range.kind {
    TypeParameters => {
      let paren = self.mark(range.owner, next_index, LeftParen)
      if has_line(input[range.span.start:paren.start]) {
        patches.push(point_patch(range.span.start, b"("))
        patches.push(blank_patch(paren))
      }
    }
    Annotation => {
      let close_index = self.token_at_or_after(range.span.start) - 1
      let close = self.mark(range.owner, close_index, RightParen)
      let arrow = self.mark(range.owner, next_index, Arrow)
      if has_line(input[close.end:arrow.start]) {
        patches.push(point_patch(close.end, b"=>"))
        patches.push(blank_patch(arrow))
      }
    }
    _ => ()
  }
}

///|
fn RangePlanner::assertion_patches(
  self : RangePlanner,
  range : Erasure,
  patches : Array[Patch],
) -> Unit raise @ast.AstError {
  let span = self.tree.span(range.owner)
  match self.tree.data(range.owner) {
    AsExpression(operand, _) | SatisfiesExpression(operand, _) => {
      let operand = runtime_expression(self.tree, operand)
      if operand.kind
        is (BinaryExpression
        | LogicalExpression
        | ConditionalExpression
        | AssignmentExpression
        | SequenceExpression
        | StringLiteral) {
        patches.push(point_patch(span.start, b"("))
        patches.push(point_patch(range.span.start, b")"))
      }
    }
    TypeAssertionExpression(_, _) => {
      patches.push(point_patch(span.start, b"("))
      patches.push(point_patch(span.end, b")"))
    }
    _ => ()
  }
}

///|
/// Keep a string from becoming a directive after a type-only declaration vanishes.
fn RangePlanner::declaration_directives(
  self : RangePlanner,
  body : @ast.IndexRange,
  patches : Array[Patch],
) -> Unit raise @ast.AstError {
  let mut removed = false
  for i in 0..<body.length() {
    let item = self.tree.list_at(body, i)
    if erased_child(self.tree, item) {
      removed = true
      continue
    }
    if (self.tree.flags(item) & @ast.DIRECTIVE) != 0U {
      continue
    }
    if removed &&
      self.tree.data(item) is ExpressionStatement(expression) &&
      self.tree.kind(expression) == StringLiteral {
      let span = self.tree.span(expression)
      patches.push(point_patch(span.start, b"("))
      patches.push(point_patch(span.end, b")"))
    }
    break
  }
}

///|
/// Add a terminator when erasure changed an actual statement boundary.
fn RangePlanner::statement_patches(
  self : RangePlanner,
  patches : Array[Patch],
) -> Unit raise @ast.AstError {
  let erased_end : Set[Int32] = Set([])
  let erased_statements : Map[Int32, Int32] = Map([])
  for range in self.ranges {
    if range.kind is (TypeDeclaration | ClassTypeMember) {
      erased_statements[range.span.start] = range.span.end
    } else {
      erased_end.insert(range.span.end)
    }
  }
  if !erased_statements.is_empty() {
    let pending = [self.tree.root()]
    while pending.pop() is Some(id) {
      match self.tree.data(id) {
        Program(body, _, _) => self.declaration_directives(body, patches)
        FunctionDeclaration(_, _, _, _, body)
        | FunctionExpression(_, _, _, _, body)
        | ArrowFunctionExpression(_, _, _, body, false) =>
          if self.tree.data(body) is Block(items) {
            self.declaration_directives(items, patches)
          }
        _ => ()
      }
      for i in 0..<self.tree.child_count(id) {
        let child = self.tree.child_at(id, i)
        if !erased_child(self.tree, child) {
          pending.push(child)
        }
      }
    }
  }
  let opened : Set[Int32] = Set([])
  for patch in patches {
    if patch.text == b"(" {
      opened.insert(patch.span.start)
    }
  }
  let pending = [self.tree.root()]
  while pending.pop() is Some(id) {
    if self.tree.kind(id)
      is (ExpressionStatement
      | VariableStatement
      | ReturnStatement
      | ThrowStatement
      | BreakStatement
      | ContinueStatement
      | DoWhileStatement
      | DebuggerStatement
      | TypedPropertyDefinition
      | PropertyDefinition) {
      let end = self.tree.span(id).end
      let next_index = self.token_at_or_after(end)
      if self.tokens.get(next_index - 1) is Some(last) && last.kind != Semicolon {
        let mut following = next_index
        while self.tokens.get(following) is Some(next) &&
              erased_statements.get(next.span.start) is Some(erased_end) {
          following = self.token_at_or_after(erased_end)
        }
        if self.tokens.get(following) is Some(next) &&
          (next.newline_before() || following != next_index) &&
          (
            opened.contains(next.span.start) ||
            (
              (erased_end.contains(end) || following != next_index) &&
              next.kind
              is (LeftParen
              | LeftBracket
              | NoSubstitutionTemplate
              | TemplateHead
              | Slash
              | RegExpLiteral
              | Plus
              | Minus)
            )
          ) {
          patches.push(point_patch(end, b";"))
        }
      }
    }
    for i in 0..<self.tree.child_count(id) {
      let child = self.tree.child_at(id, i)
      if !erased_child(self.tree, child) {
        pending.push(child)
      }
    }
  }
}

///|
fn collect_patches(
  parsed : @parser.ParseResult,
  ranges : Array[Erasure],
) -> Array[Patch] raise {
  let planner : RangePlanner = {
    tree: parsed.tree,
    tokens: parsed.tokens(),
    ranges,
    runtime_error: None,
    token_hint: 0,
  }
  let patches : Array[Patch] = []
  for range in ranges {
    match range.kind {
      AssertionPrefix | AssertionSuffix =>
        planner.assertion_patches(range, patches)
      Annotation | TypeParameters if parsed.tree.kind(range.owner) ==
        ArrowFunctionExpression => planner.arrow_patches(range, patches)
      _ => ()
    }
  }
  planner.statement_patches(patches)
  patches
}

///|
fn punctuator_order(text : Bytes) -> Int32 {
  if text == b")" {
    0
  } else if text == b";" {
    1
  } else {
    2
  }
}

///|
fn render_patched(
  input : BytesView,
  ranges : ArrayView[Erasure],
  patches : Array[Patch],
  max_output : Int32,
) -> BytesView raise {
  let mut length = input.length()
  if length > max_output {
    raise OutputBudget(OutputBudgetExceeded, { start: 0, end: 0, })
  }
  for patch in patches {
    if patch.text.length() > max_output - length {
      raise OutputBudget(OutputBudgetExceeded, patch.span)
    }
    length += patch.text.length()
  }
  for range in ranges {
    patches.push(blank_patch(range.span))
  }
  patches.sort_by((a, b) => {
    if a.span.start != b.span.start {
      a.span.start.compare(b.span.start)
    } else if a.span.end != b.span.end {
      a.span.end.compare(b.span.end)
    } else {
      punctuator_order(a.text).compare(punctuator_order(b.text))
    }
  })
  let output = @buffer.Buffer(capacity=length)
  let mut cursor = 0
  for patch in patches {
    let { start, end, } = patch.span
    if start < cursor || end < start || end > input.length() {
      raise UnrecognizedBoundary(patch.span)
    }
    output.write_bytesview(input[cursor:start])
    output.write_bytesview(patch.text)
    write_mask(output, input[start:end])
    cursor = end
  }
  output.write_bytesview(input[cursor:])
  output.to_bytes()[:]
}
