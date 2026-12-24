///|
/// Value-only argument result; first/second IDs serve import without list copies.
#valtype
priv struct Arguments {
  nodes : @ast.IndexRange
  count : Int32
  end : Int32
  first : @ast.NodeId?
  second : @ast.NodeId?
  has_spread : Bool
  trailing_comma : Bool
}

///|
/// Parse AssignmentExpression arguments and spread using the shared scratch list.
fn Context::arguments(
  self : Context,
  retain_list~ : Bool = true,
  module_call~ : Bool = false,
) -> Arguments raise {
  let open = self.current
  self.advance()
  let base = self.scratch.length()
  let mut end = open.span.end
  let mut count = 0
  let mut first : @ast.NodeId? = None
  let mut second : @ast.NodeId? = None
  let mut has_spread = false
  let mut trailing_comma = false
  for ;; {
    if module_call && self.module_argument_anchor() {
      break
    }
    if self.current.kind
      is (RightParen | RightBracket | RightBrace | Semicolon | Eof) {
      break
    }
    let before = self.current.span.start
    let spread = self.current.kind == Ellipsis
    if spread {
      end = self.current.span.end
      self.advance()
      has_spread = true
      if module_call && self.module_argument_anchor() {
        break
      }
    }
    let argument = self.expression(2)
    let id = if spread {
      self.builder.spread(argument.id, { start: before, end: argument.end, })
    } else {
      argument.id
    }
    if count == 0 {
      first = Some(id)
    } else if count == 1 {
      second = Some(id)
    }
    count += 1
    if retain_list {
      self.scratch_push(self.scratch, id)
    }
    end = argument.end
    if self.current.kind == Comma {
      self.advance()
      trailing_comma = self.current.kind == RightParen
      continue
    }
    break
  }
  let nodes = self.list(base)
  if self.current.kind == RightParen {
    end = self.current.span.end
    self.advance()
  } else {
    ignore(self.expect(RightParen, "')'"))
  }
  { nodes, count, end, first, second, has_spread, trailing_comma, }
}

///|
/// Build an ordinary/optional call link without wrapping its continuous chain.
fn Context::call_link(
  self : Context,
  callee : Parsed,
  optional : Bool,
  types? : ExpressionTypeArguments,
) -> Parsed raise {
  let (arguments, end, flags) = if self.current.kind == LeftParen {
    let arguments = self.arguments()
    (arguments.nodes, arguments.end, types.map_or(0U, types => types.flags))
  } else {
    ignore(self.expect(LeftParen, "'('"))
    (
      self.builder.list([]),
      types.map_or(callee.end, types => types.end),
      @ast.RECOVERED,
    )
  }
  let span : @source.Span = { start: callee.start, end, }
  {
    id: self.builder.call(
      callee.id,
      arguments,
      span,
      optional~,
      types?=types.map(types => types.nodes),
      flags~,
    ),
    start: span.start,
    end: span.end,
    facts: 0U,
  }
}
