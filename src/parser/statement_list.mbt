///|
/// A completed shared statement list and its source extent, returned inline.
#valtype
priv struct StatementList {
  body : @ast.IndexRange
  end : Int32
}

///|
/// Parse source-order list items, leaving a block's closing brace to its owner.
fn Context::statement_list(
  self : Context,
  in_block~ : Bool,
  previous_end : Int32,
  in_switch~ : Bool = false,
  directives~ : Bool = false,
  modules~ : Bool = false,
) -> StatementList raise {
  let base = self.scratch.length()
  let legacy_base = self.legacy_directives.length()
  let mut prologue = directives
  let mut end = previous_end
  for ;; {
    if self.current.kind == Eof ||
      (in_block && self.current.kind == RightBrace) ||
      (in_switch && self.current.kind is (KwCase | KwDefault)) {
      break
    }
    let before = self.current.span.start
    let statement = if self.current.kind == RightBrace {
      let token = self.current
      self.error(UnexpectedToken, token.span)
      self.advance()
      Parsed::{
        id: self.builder.error_node(token.span),
        start: token.span.start,
        end: token.span.end,
        facts: 0U,
      }
    } else {
      self.statement(
        directive=prologue,
        resource_scope=in_block || self.source_type != Script,
        modules~,
      )
    }
    self.scratch.push(statement.id)
    if prologue && (statement.facts & FACT_STRING_LITERAL) != 0U {
      if !self.strict && (statement.facts & FACT_USE_STRICT) != 0U {
        self.strict = true
        for index in legacy_base..<self.legacy_directives.length() {
          self.error(InvalidStringEscape, self.legacy_directives[index])
        }
        self.legacy_directives.truncate(legacy_base)
      }
    } else {
      prologue = false
      self.legacy_directives.truncate(legacy_base)
    }
    end = statement.end
    if self.current.span.start == before && self.current.kind != Eof {
      self.advance()
    }
  }
  let body = self.builder.statement_list(self.scratch[base:])
  self.scratch.truncate(base)
  self.legacy_directives.truncate(legacy_base)
  { body, end, }
}
