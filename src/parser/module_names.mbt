///|
/// Check only escaped string export names for isolated UTF-16 surrogates.
fn Context::module_export_string(
  self : Context,
  token : @lexer.Token,
) -> Unit raise {
  if (token.flags & @lexer.HAS_ESCAPE) == 0U {
    return
  }
  let raw = self.scanner.source().slice(token.span).unwrap()
  self.charge(raw.length())
  let units = token.string_text(self.scanner.source()).units()
  let mut index = 0
  while index < units.length() {
    self.charge(1)
    let unit = units[index].to_uint()
    if unit >= 0xd800U && unit <= 0xdbffU {
      if index + 1 >= units.length() ||
        units[index + 1] < 0xdc00 ||
        units[index + 1] > 0xdfff {
        self.error(InvalidModuleExportName, token.span)
        return
      }
      self.charge(1)
      index += 2
    } else if unit >= 0xdc00U && unit <= 0xdfffU {
      self.error(InvalidModuleExportName, token.span)
      return
    } else {
      index += 1
    }
  }
}

///|
/// Read IdentifierName/StringLiteral while keeping raw Name and Binding roles apart.
fn Context::module_name(
  self : Context,
  export_name~ : Bool = true,
) -> Parsed raise {
  let token = self.current
  let id = if token.kind == StringLiteral {
    if export_name {
      self.module_export_string(token)
    }
    self.literal(token)
  } else if token.kind.is_identifier_name() {
    self.builder.identifier(token.span, role=Name)
  } else {
    self.diagnostics.push(
      @diagnostics.Diagnostic(ExpectedToken, token.span, parameters=[
        Text("an identifier or string literal"),
      ]),
    )
    let missing = token.kind
      is (Eof
      | Comma
      | Colon
      | Semicolon
      | RightBrace
      | RightParen
      | RightBracket)
    let span : @source.Span = {
      start: token.span.start,
      end: if missing {
        token.span.start
      } else {
        token.span.end
      },
    }
    if !missing {
      self.advance()
    }
    return {
      id: self.builder.error_node(span),
      start: span.start,
      end: span.end,
      facts: 0U,
    }
  }
  self.advance()
  { id, start: token.span.start, end: token.span.end, facts: 0U, }
}

///|
/// Reuse an original token for an unaliased binding without scanning it a second time.
fn Context::import_binding(
  self : Context,
  token : @lexer.Token,
  consume : Bool,
) -> Parsed raise {
  if token.kind.is_identifier_name() {
    let properties = token.kind.properties()
    let invalid = (
        properties &
        (
          @lexer.CATEGORY_RESERVED |
          @lexer.CATEGORY_STRICT |
          @lexer.CATEGORY_AWAIT_CONTEXT
        )
      ) !=
      0U
    if invalid &&
      consume &&
      token.newline_before() &&
      module_recovery_anchor(token.kind) {
      self.error(InvalidBindingIdentifier, token.span)
      let span : @source.Span = {
        start: token.span.start,
        end: token.span.start,
      }
      return {
        id: self.builder.error_node(span),
        start: span.start,
        end: span.end,
        facts: 0U,
      }
    }
    let source = self.scanner.source()
    let raw = source.slice(token.span).unwrap()
    let name = if (token.flags & @lexer.HAS_ESCAPE) != 0U {
      self.charge(raw.length())
      token.identifier_text(source)
    } else {
      raw
    }
    if invalid || name == b"eval" || name == b"arguments" {
      self.error(InvalidBindingIdentifier, token.span)
    }
    let id = self.builder.identifier(token.span, role=Binding)
    if consume {
      self.advance()
    }
    self.scratch_push(self.parameter_scratch, token)
    return {
      id,
      start: token.span.start,
      end: token.span.end,
      facts: FACT_IDENTIFIER,
    }
  }
  self.error(InvalidBindingIdentifier, token.span)
  let missing = token.kind
    is (Eof
    | Comma
    | Semicolon
    | RightBrace
    | RightParen
    | RightBracket
    | KwFrom)
  let span : @source.Span = {
    start: token.span.start,
    end: if missing {
      token.span.start
    } else {
      token.span.end
    },
  }
  if consume && !missing {
    self.advance()
  }
  {
    id: self.builder.error_node(span),
    start: span.start,
    end: span.end,
    facts: 0U,
  }
}

///|
/// Preserve a later statement after malformed module tails at a line boundary.
fn module_recovery_anchor(kind : @lexer.TokenKind) -> Bool {
  kind
  is (KwVar
  | KwLet
  | KwConst
  | KwFunction
  | KwClass
  | KwIf
  | KwWhile
  | KwDo
  | KwFor
  | KwSwitch
  | KwTry
  | KwThrow
  | KwReturn
  | KwBreak
  | KwContinue
  | KwDebugger
  | KwImport
  | KwExport)
}

///|
/// Consume bounded malformed clause content, leaving caller separators and anchors.
fn Context::module_tail(self : Context, initial_end : Int32) -> Int32 raise {
  let mut nesting = 0
  let mut end = initial_end
  for ;; {
    let kind = self.current.kind
    if kind == Eof ||
      (
        nesting == 0 &&
        (
          kind is (Comma | Semicolon | RightBrace | RightParen | RightBracket) ||
          (self.current.newline_before() && module_recovery_anchor(kind))
        )
      ) {
      break
    }
    if kind is (LeftParen | LeftBracket | LeftBrace) {
      if nesting >= self.max_depth - self.depth {
        raise WorkLimit
      }
      nesting += 1
    } else if kind is (RightParen | RightBracket | RightBrace) {
      nesting -= 1
    }
    end = self.current.span.end
    self.advance()
  }
  end
}

///|
/// Keep arbitrary module specifier UTF-16 string values, including isolated units.
fn Context::module_source(self : Context) -> Parsed raise {
  let token = self.current
  if token.kind == StringLiteral {
    let id = self.literal(token)
    self.advance()
    return { id, start: token.span.start, end: token.span.end, facts: 0U, }
  }
  self.error(InvalidModuleSpecifier, token.span)
  let end = self.module_tail(token.span.start)
  let span : @source.Span = { start: token.span.start, end, }
  {
    id: self.builder.error_node(span),
    start: span.start,
    end: span.end,
    facts: 0U,
  }
}
