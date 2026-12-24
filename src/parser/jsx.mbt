///|
/// Advance after a JSX delimiter with the lexical goal chosen by its grammar owner.
fn Context::advance_jsx(
  self : Context,
  goal : @lexer.LexicalGoal,
) -> Unit raise ParseStop {
  self.advance(goal~)
}

///|
fn Context::jsx_simple_name(
  self : Context,
  anchor : Int32,
) -> (@ast.NodeId, Int32) raise {
  let name = self.current
  if name.kind == JsxIdentifier {
    self.advance_jsx(JsxTag)
    (self.builder.identifier(name.span, role=Name), name.span.end)
  } else {
    (self.missing_type(anchor, "a JSX name"), anchor)
  }
}

///|
fn Context::jsx_name(self : Context, members : Bool) -> Parsed raise {
  let start = self.current.span.start
  let (name, first_end) = self.jsx_simple_name(start)
  let mut name = name
  let mut end = first_end
  let mut allow_colon = true
  while (self.current.kind == Colon && allow_colon) ||
        (members && self.current.kind == Dot) {
    let sep = self.current
    if self.builder.kind(name) == ErrorNode {
      break
    }
    self.advance_jsx(JsxTag)
    let (right, right_end) = self.jsx_simple_name(sep.span.end)
    let missing = self.builder.kind(right) == ErrorNode
    let flags = (if missing { @ast.RECOVERED } else { 0U }) |
      (if sep.kind == Colon { @ast.JSX_NAMESPACE_NAME } else { 0U })
    end = right_end
    name = self.builder.jsx_qualified_name(name, right, { start, end, }, flags~)
    if sep.kind == Colon || missing {
      break
    }
    allow_colon = false
  }
  { id: name, start, end, facts: 0U, }
}

///|
/// Compare raw name segments and punctuation independently of spacing.
fn Context::jsx_names_match(
  self : Context,
  left : @ast.NodeId?,
  right : @ast.NodeId?,
) -> Bool raise {
  match (left, right) {
    (None, None) => true
    (Some(left), Some(right)) =>
      for left = left, right = right {
        self.charge(1)
        match (self.builder.data(left), self.builder.data(right)) {
          (Identifier(a), Identifier(b)) => {
            self.charge(a.end - a.start)
            self.charge(b.end - b.start)
            let source = self.scanner.source()
            break source.slice(a).unwrap() == source.slice(b).unwrap()
          }
          (JsxQualifiedName(a, x), JsxQualifiedName(b, y)) => {
            if (self.builder.flags(left) & @ast.JSX_NAMESPACE_NAME) !=
              (self.builder.flags(right) & @ast.JSX_NAMESPACE_NAME) ||
              !self.jsx_names_match(Some(x), Some(y)) {
              break false
            }
            continue a, b
          }
          (ErrorNode, _) | (_, ErrorNode) => break true
          _ => break false
        }
      }
    _ => false
  }
}

///|
/// The consumed name of a closing tag can be handed to an ancestor on recovery.
#valtype
priv struct JsxClose {
  tag : @ast.NodeId
  name : @ast.NodeId?
  span : @source.Span
  terminated : Bool
}

///|
fn Context::jsx_close(self : Context) -> JsxClose raise {
  let start = self.current.span.start
  let before = self.diagnostics.length()
  self.advance_jsx(JsxTag)
  let slash = self.current.span
  self.advance_jsx(JsxTag)
  let (name, name_end) : (@ast.NodeId?, Int32) = if self.current.kind ==
    GreaterThan {
    (None, slash.end)
  } else {
    let name = self.jsx_name(true)
    (Some(name.id), name.end)
  }
  let terminated = self.current.kind == GreaterThan
  let end = if terminated { self.current.span.end } else { name_end }
  if !terminated {
    ignore(self.expect(GreaterThan, "'>'"))
  }
  let span : @source.Span = { start, end, }
  let flags = if self.diagnostics.length() == before {
    0U
  } else {
    @ast.RECOVERED
  }
  let tag = self.builder.jsx_closing(name, span, flags~)
  { tag, name, span, terminated, }
}

///|
fn Context::jsx_expect_brace(
  self : Context,
  after : @lexer.LexicalGoal,
  fallback : Int32,
) -> Int32 raise {
  if self.current.kind != RightBrace {
    if after == JsxText && self.jsx_close_prefix() {
      let span = self.current.span
      self.diagnostics.push(
        @diagnostics.Diagnostic(
          ExpectedToken,
          { start: span.start, end: span.end + 1, },
          parameters=[Text("'}'")],
        ),
      )
    } else {
      ignore(self.expect(RightBrace, "'}'"))
    }
    return fallback
  }
  let end = self.current.span.end
  self.advance_jsx(after)
  end
}

///|
fn Context::jsx_close_prefix(self : Context) -> Bool {
  if self.current.kind != LessThan {
    return false
  }
  let bytes = self.scanner.source().bytes()
  let end = self.current.span.end
  end < bytes.length() && bytes[end] == b'/'
}

///|
/// Recover a missing brace before a close without stealing a valid relational regexp.
fn Context::jsx_slot_ends_before_close(self : Context) -> Bool raise {
  if !self.jsx_close_prefix() {
    return false
  }
  self.charge(1)
  let checkpoint = self.scanner.checkpoint() catch {
    @lexer.CheckpointError::LimitExceeded => raise ParseStop::WorkLimit
    error => raise error
  }
  let slash = {
    errdefer self.scanner.rewind(checkpoint)
    let token = self.scanner.peek(goal=RegExp)
    self.speculative_bytes()
    token
  }
  self.scanner.rewind(checkpoint)
  slash.kind != RegExpLiteral
}

///|
fn Context::jsx_expression_slot(
  self : Context,
  after : @lexer.LexicalGoal,
  children : Bool,
) -> Parsed raise {
  let start = self.current.span.start
  let open_end = self.current.span.end
  let before = self.diagnostics.length()
  self.advance_jsx(Div)
  let spread = children && self.current.kind == Ellipsis
  if spread {
    self.advance_jsx(Div)
  }
  let (value, fallback) : (@ast.NodeId?, Int32) = if children &&
    !spread &&
    self.current.kind == RightBrace {
    (None, open_end)
  } else {
    let value = self.expression(1, jsx_slot=children)
    (Some(value.id), value.end)
  }
  let end = self.jsx_expect_brace(after, fallback)
  let flags = (if self.diagnostics.length() == before {
      0U
    } else {
      @ast.RECOVERED
    }) |
    (if spread { @ast.JSX_SPREAD } else { 0U })
  let id = self.builder.jsx_expression(value, { start, end, }, flags~)
  { id, start, end, facts: 0U, }
}

///|
fn Context::jsx_attribute(self : Context) -> @ast.NodeId raise {
  let start = self.current.span.start
  let before = self.diagnostics.length()
  if self.current.kind == LeftBrace {
    self.advance_jsx(Div)
    ignore(self.expect(Ellipsis, "'...'"))
    let value = self.expression(2)
    let end = self.jsx_expect_brace(JsxTag, value.end)
    return self.builder.jsx_spread_attribute(
      value.id,
      { start, end, },
      flags=if self.diagnostics.length() == before {
        0U
      } else {
        @ast.RECOVERED
      },
    )
  }
  let name = self.jsx_name(false)
  let mut end = name.end
  let value = if self.current.kind == Equals {
    let equals = self.current.span
    self.advance_jsx(JsxAttribute)
    let token = self.current
    let (value, value_end) = match token.kind {
      StringLiteral => {
        self.advance_jsx(JsxTag)
        (self.builder.jsx_text(token.span, quoted=true), token.span.end)
      }
      LeftBrace => {
        let value = self.jsx_expression_slot(JsxTag, false)
        (value.id, value.end)
      }
      LessThan => {
        let (value, _) = self.jsx_tree(JsxTag)
        (value.id, value.end)
      }
      _ => {
        self.error(UnexpectedToken, token.span)
        let end = if token.kind is (GreaterThan | Slash | Eof) {
          equals.end
        } else {
          self.advance_jsx(JsxTag)
          token.span.end
        }
        (self.builder.error_node({ start: equals.end, end, }), end)
      }
    }
    end = value_end
    Some(value)
  } else {
    None
  }
  self.builder.jsx_attribute(
    name.id,
    value,
    { start, end, },
    flags=if self.diagnostics.length() == before { 0U } else { @ast.RECOVERED },
  )
}

///|
/// Read a bounded JSX tree. Only successful closers select the next lexical goal.
fn Context::jsx_tree(
  self : Context,
  after : @lexer.LexicalGoal,
  nested~ : Bool = false,
) -> (Parsed, JsxClose?) raise {
  self.enter()
  let start = self.current.span.start
  let before = self.diagnostics.length()
  let open_start = self.current.span
  self.advance_jsx(JsxTag)
  if self.current.kind == Slash {
    let mut end = self.current.span.end
    self.error(ExpectedExpression, open_start)
    while !(self.current.kind is (GreaterThan | Semicolon | Eof)) {
      end = self.current.span.end
      self.advance_jsx(JsxTag)
    }
    if self.current.kind == GreaterThan {
      end = self.current.span.end
      self.advance_jsx(after)
    }
    let id = self.builder.error_node({ start, end, })
    self.leave()
    return ({ id, start, end, facts: 0U, }, None)
  }
  let (name, name_end) : (@ast.NodeId?, Int32) = if self.current.kind ==
    GreaterThan {
    (None, open_start.end)
  } else {
    let name = self.jsx_name(true)
    (Some(name.id), name.end)
  }
  let attributes_base = self.scratch.length()
  let mut end = name_end
  let type_arguments = if name is Some(name) &&
    self.builder.kind(name) != ErrorNode &&
    self.lang == Tsx &&
    self.current.kind == LessThan {
    let (types, type_end, _) = self.type_arguments(goal=JsxTag)
    end = type_end
    Some(types)
  } else {
    None
  }
  while self.current.kind is (JsxIdentifier | LeftBrace) {
    let position = self.current.span.start
    let attribute = self.jsx_attribute()
    end = self.builder.span(attribute).end
    self.scratch_push(self.scratch, attribute)
    if self.current.span.start == position {
      self.advance_jsx(JsxTag)
    }
  }
  let attributes = self.list(attributes_base)
  let self_closing = self.current.kind == Slash
  if self_closing {
    end = self.current.span.end
    self.advance_jsx(JsxTag)
  }
  let terminated = self.current.kind == GreaterThan
  if terminated {
    end = self.current.span.end
    self.advance_jsx(if self_closing { after } else { JsxText })
  } else {
    ignore(self.expect(GreaterThan, "'>'"))
  }
  let opening_span : @source.Span = { start, end, }
  let open_flags = (if self_closing { @ast.JSX_SELF_CLOSING } else { 0U }) |
    (if self.diagnostics.length() == before { 0U } else { @ast.RECOVERED })
  let opening = self.builder.jsx_opening(
    name,
    attributes,
    opening_span,
    type_arguments?,
    flags=open_flags,
  )
  let base = self.scratch.length()
  let mut pending : JsxClose? = None
  if terminated && !self_closing {
    while self.current.kind != Eof {
      let token = self.current
      match token.kind {
        JsxText => {
          self.scratch_push(self.scratch, self.builder.jsx_text(token.span))
          end = token.span.end
          self.advance_jsx(JsxText)
        }
        LeftBrace => {
          let child = self.jsx_expression_slot(JsxText, true)
          end = child.end
          self.scratch_push(self.scratch, child.id)
        }
        LessThan => {
          self.charge(1)
          let next = self.scanner.peek(goal=JsxTag)
          self.speculative_bytes()
          if next.kind == Slash {
            pending = Some(self.jsx_close())
            break
          }
          let (child, closer) = self.jsx_tree(JsxText, nested=true)
          self.scratch_push(self.scratch, child.id)
          end = child.end
          if closer is Some(_) {
            pending = closer
            break
          }
        }
        _ => {
          if token.kind != Unknown {
            self.error(UnexpectedToken, token.span)
          }
          self.advance_jsx(JsxText)
          end = token.span.end
        }
      }
    }
  }
  let mut closing : @ast.NodeId? = None
  if pending is Some(tag) {
    if self.jsx_names_match(name, tag.name) {
      closing = Some(tag.tag)
      pending = None
      end = tag.span.end
      if tag.terminated {
        self.advance_jsx(after)
      }
    } else {
      let mismatch = if name is Some(name) {
        self.builder.span(name)
      } else {
        opening_span
      }
      self.diagnostics.push(
        @diagnostics.Diagnostic(ExpectedToken, mismatch, parameters=[
          Text("a matching JSX closing tag"),
        ]),
      )
      if nested {
        end = tag.span.start
      } else {
        closing = Some(tag.tag)
        pending = None
        end = tag.span.end
        if tag.terminated {
          self.advance_jsx(after)
        }
      }
    }
  } else if terminated && !self_closing {
    self.diagnostics.push(
      @diagnostics.Diagnostic(ExpectedToken, self.current.span, parameters=[
        Text("a JSX closing tag"),
      ]),
    )
  }
  let children = self.list(base)
  let flags = if self.diagnostics.length() == before {
    0U
  } else {
    @ast.RECOVERED
  }
  let id = self.builder.jsx_element(
    opening,
    children,
    closing,
    { start, end, },
    flags~,
  )
  self.leave()
  ({ id, start, end, facts: 0U, }, pending)
}
