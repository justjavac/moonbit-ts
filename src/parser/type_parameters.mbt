///|
/// Read the annotation owned by a formal or return-type colon.
fn Context::optional_type_annotation(self : Context) -> @ast.NodeId? raise {
  if self.current.kind != Colon {
    return None
  }
  let anchor = self.current.span.end
  self.advance()
  let (annotation, _) = self.type_annotation(anchor)
  Some(annotation)
}

///|
fn Context::type_parameters(self : Context) -> @ast.IndexRange? raise {
  if self.current.kind != LessThan {
    return None
  }
  let base = self.scratch.length()
  let mut end = self.current.span.end
  self.advance()
  while !is_type_close(self.current.kind) {
    let (parameter, parameter_end) = self.type_parameter(end)
    self.scratch_push(self.scratch, parameter)
    end = parameter_end
    if self.current.kind != Comma {
      break
    }
    end = self.current.span.end
    self.advance()
  }
  ignore(self.type_close(end))
  Some(self.list(base))
}

///|
fn Context::type_parameter(
  self : Context,
  anchor : Int32,
) -> (@ast.NodeId, Int32) raise {
  let token = self.current
  let mut flags = 0U
  let mut end = token.span.end
  let (name, start) = if self.identifier_allowed(token) {
    self.advance()
    (self.builder.identifier(token.span, role=Binding), token.span.start)
  } else {
    end = anchor
    flags = @ast.RECOVERED
    (self.missing_type(anchor, "a type parameter name"), anchor)
  }
  let constraint = if self.current.kind == KwExtends {
    let anchor = self.current.span.end
    self.advance()
    let (annotation, annotation_end) = self.type_annotation(anchor)
    end = annotation_end
    flags = flags | (self.builder.flags(annotation) & @ast.RECOVERED)
    Some(annotation)
  } else {
    None
  }
  let default_type = if self.current.kind == Equals {
    let anchor = self.current.span.end
    self.advance()
    let (annotation, annotation_end) = self.type_annotation(anchor)
    end = annotation_end
    flags = flags | (self.builder.flags(annotation) & @ast.RECOVERED)
    Some(annotation)
  } else {
    None
  }
  (
    self.builder.type_parameter(
      name,
      constraint,
      default_type,
      { start, end, },
      flags~,
    ),
    end,
  )
}

///|
/// Keep TS parameter syntax in direct slots while preserving the runtime header rules.
fn Context::typed_parameter(
  self : Context,
  first : @lexer.Token,
  binding : Parsed,
  rest : Bool,
) -> Parsed raise {
  let optional = self.current.kind == QuestionMark
  let mut end = binding.end
  let mut flags = self.builder.flags(binding.id) & @ast.RECOVERED
  if optional {
    end = self.current.span.end
    self.advance()
    flags = flags | @ast.PARAMETER_OPTIONAL
  }
  if rest {
    flags = flags | @ast.PARAMETER_REST
  }
  let annotation = self.optional_type_annotation()
  if annotation is Some(annotation) {
    end = self.builder.span(annotation).end
    flags = flags | (self.builder.flags(annotation) & @ast.RECOVERED)
  }
  let initializer = if self.current.kind == Equals {
    self.advance()
    let value = self.expression(2)
    end = value.end
    Some(value.id)
  } else {
    None
  }
  let span : @source.Span = { start: first.span.start, end, }
  if (rest && optional) || ((rest || optional) && initializer is Some(_)) {
    self.diagnostics.push(
      @diagnostics.Diagnostic(InvalidParameter, span, parameters=[
        Text(
          if rest {
            "rest cannot be optional or have an initializer"
          } else {
            "optional parameter cannot have an initializer"
          },
        ),
      ]),
    )
    flags = flags | @ast.RECOVERED
  }
  let id = self.builder.typed_parameter(
    binding.id,
    annotation,
    initializer,
    span,
    flags~,
  )
  let facts = if rest {
    FACT_PARAMETER_REST | FACT_PARAMETER_NON_SIMPLE
  } else if initializer is Some(_) ||
    self.builder.kind(binding.id) != Identifier {
    FACT_PARAMETER_NON_SIMPLE
  } else {
    0U
  }
  { id, start: span.start, end: span.end, facts, }
}
