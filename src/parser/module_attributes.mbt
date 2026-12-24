///|
/// A syntax/presence-preserving attributes result returned inline with its end.
#valtype
priv struct ParsedAttributes {
  attributes : @ast.ImportAttributes
  end : Int32
}

///|
/// Detect standard with or an exact legacy assert without an intervening newline.
fn Context::starts_module_attributes(self : Context) -> Bool {
  self.current.kind == KwWith ||
  (
    self.current.kind == KwAssert &&
    !self.current.newline_before() &&
    (self.current.flags & @lexer.HAS_ESCAPE) == 0U
  )
}

///|
/// Parse standard with and explicitly versioned legacy assert in shared scratch.
fn Context::module_attributes(
  self : Context,
  previous_end : Int32,
) -> ParsedAttributes raise {
  if !self.starts_module_attributes() {
    return { attributes: Absent, end: previous_end, }
  }
  let keyword = self.current
  let legacy = keyword.kind == KwAssert
  if legacy && self.import_assertions == Disabled {
    self.error(UnsupportedModuleExtension, keyword.span)
  }
  if !self.expect(keyword.kind, if legacy { "'assert'" } else { "'with'" }) {
    self.advance()
  }
  let empty = @ast.IndexRange::checked(0, 0, 0).unwrap()
  let opening = self.current
  if !self.expect(LeftBrace, "'{'") {
    return {
      attributes: if legacy {
        LegacyAssert(empty)
      } else {
        Present(empty)
      },
      end: keyword.span.end,
    }
  }
  let base = self.scratch.length()
  let keys = self.parameter_scratch.length()
  let mut end = opening.span.end
  for ;; {
    if self.current.kind
      is (Eof | RightBrace | Semicolon | RightParen | RightBracket) {
      break
    }
    if self.current.newline_before() &&
      module_recovery_anchor(self.current.kind) {
      self.charge(1)
      if self.lookahead().kind != Colon {
        break
      }
    }
    let before = self.current.span.start
    let diagnostics = self.diagnostics.length()
    let key_token = self.current
    let key = self.module_name(export_name=false)
    if key_token.kind == StringLiteral || key_token.kind.is_identifier_name() {
      self.scratch_push(self.parameter_scratch, key_token)
    }
    ignore(self.expect(Colon, "':'"))
    let value = if self.current.kind == StringLiteral {
      let token = self.current
      let id = self.literal(token)
      self.advance()
      Parsed::{ id, start: token.span.start, end: token.span.end, facts: 0U, }
    } else {
      let start = self.current.span.start
      self.error(InvalidImportAttribute, self.current.span)
      let end = self.module_tail(start)
      Parsed::{
        id: self.builder.error_node({ start, end, }),
        start,
        end,
        facts: 0U,
      }
    }
    end = value.end.max(key.end)
    let flags = if self.diagnostics.length() != diagnostics {
      @ast.RECOVERED
    } else {
      0U
    }
    self.scratch_push(
      self.scratch,
      self.builder.import_attribute(
        key.id,
        value.id,
        { start: key.start, end, },
        flags~,
      ),
    )
    if self.current.kind == Comma {
      self.advance()
      continue
    }
    if self.current.kind
      is (Eof | RightBrace | Semicolon | RightParen | RightBracket) {
      break
    }
    ignore(self.expect(Comma, "','"))
    if self.current.newline_before() &&
      module_recovery_anchor(self.current.kind) {
      break
    }
    if self.current.span.start == before {
      self.advance()
    }
  }
  if self.current.kind == RightBrace {
    end = self.current.span.end
    self.advance()
  } else {
    ignore(self.expect(RightBrace, "'}'"))
  }
  self.validate_import_attribute_keys(keys)
  self.parameter_scratch.truncate(keys)
  let entries = self.list(base)
  let attributes : @ast.ImportAttributes = if legacy {
    LegacyAssert(entries)
  } else {
    Present(entries)
  }
  { attributes, end, }
}
