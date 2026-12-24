///|
fn Context::import_type(
  self : Context,
  value_query~ : Bool,
) -> (@ast.NodeId, Int32) raise {
  let start = self.current.span.start
  let errors = self.diagnostics.length()
  if value_query {
    if !self.expect(KwTypeof, "'typeof'") {
      self.advance()
    }
  }
  let keyword = self.current.span
  if !self.expect(KwImport, "'import'") && self.current.kind == KwImport {
    self.advance()
  }
  let opening = self.current.span
  let anchor = if self.expect(LeftParen, "'('") {
    opening.end
  } else {
    keyword.end
  }
  let (argument, end) = self.type_annotation(anchor)
  let attributes = if self.current.kind == Comma {
    let anchor = self.current.span.end
    self.advance()
    self.import_type_attributes(anchor)
  } else {
    ParsedAttributes::{ attributes: Absent, end, }
  }
  let close = self.current.span
  let end = if self.expect(RightParen, "')'") {
    close.end
  } else {
    attributes.end
  }
  let (qualifier, end, qualifier_flags) = if self.current.kind == Dot {
    let dot = self.current.span
    self.advance()
    if self.current.kind.is_identifier_name() &&
      !(self.current.newline_before() && self.type_name_crosses_statement()) {
      let (name, end, flags) = self.type_entity_name()
      (Some(name), end, flags)
    } else {
      (Some(self.missing_type(dot.end, "a type name")), dot.end, @ast.RECOVERED)
    }
  } else {
    (None, end, 0U)
  }
  let (arguments, end, flags) = if self.type_arguments_start() {
    let (arguments, end, flags) = self.type_arguments()
    (arguments, end, flags | @ast.TYPE_ARGUMENTS_PRESENT)
  } else {
    (@ast.IndexRange::checked(0, 0, 0).unwrap(), end, 0U)
  }
  let flags = flags |
    qualifier_flags |
    (if value_query { @ast.TYPEOF_IMPORT_TYPE } else { 0U }) |
    (if self.diagnostics.length() != errors { @ast.RECOVERED } else { 0U })
  (
    self.builder.import_type(
      argument,
      qualifier,
      arguments,
      attributes.attributes,
      { start, end, },
      flags~,
    ),
    end,
  )
}

///|
/// Read a type import's attribute wrapper independently of module feature flags.
fn Context::import_type_attributes(
  self : Context,
  anchor : Int32,
) -> ParsedAttributes raise {
  let outer = self.current.span
  let outer_end = if self.expect(LeftBrace, "'{'") { outer.end } else { anchor }
  let keyword = self.current
  let legacy = keyword.kind == KwAssert
  let end = if keyword.kind is (KwWith | KwAssert) {
    if !self.expect(keyword.kind, if legacy { "'assert'" } else { "'with'" }) {
      self.advance()
    }
    keyword.span.end
  } else {
    ignore(self.expect(KwWith, "'with'"))
    outer_end
  }
  let colon = self.current.span
  let end = if self.expect(Colon, "':'") { colon.end } else { end }
  let (entries, end) = self.import_type_attribute_list(end)
  let end = if self.current.kind == Comma {
    let end = self.current.span.end
    self.advance()
    end
  } else {
    end
  }
  let close = self.current.span
  {
    attributes: if legacy {
      LegacyAssert(entries)
    } else {
      Present(entries)
    },
    end: if self.expect(RightBrace, "'}'") {
      close.end
    } else {
      end
    },
  }
}

///|
fn Context::import_type_attribute_list(
  self : Context,
  anchor : Int32,
) -> (@ast.IndexRange, Int32) raise {
  let open = self.current.span
  if !self.expect(LeftBrace, "'{'") {
    return (@ast.IndexRange::checked(0, 0, 0).unwrap(), anchor)
  }
  let base = self.scratch.length()
  let mut end = open.end
  while self.current.kind == StringLiteral ||
        self.current.kind.is_identifier_name() {
    let errors = self.diagnostics.length()
    let key = self.module_name(export_name=false)
    ignore(self.expect(Colon, "':'"))
    let value = self.expression(2)
    end = value.end.max(key.end)
    let flags = if self.diagnostics.length() != errors {
      @ast.RECOVERED
    } else {
      0U
    }
    self.scratch_push(
      self.scratch,
      self.builder.import_type_attribute(
        key.id,
        value.id,
        { start: key.start, end, },
        flags~,
      ),
    )
    if !(self.current.kind is (Comma | Semicolon)) {
      break
    }
    end = self.current.span.end
    self.advance()
  }
  let close = self.current.span
  if self.expect(RightBrace, "'}'") {
    end = close.end
  }
  (self.list(base), end)
}
