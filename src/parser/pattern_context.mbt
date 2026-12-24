///|
/// Omitted grouping remains an ordered, inline source-local marker.
#valtype
priv struct GroupOrigin {
  id : @ast.NodeId
  span : @source.Span
}

///|
/// Delay expression-only cover errors until the owning container is known.
#valtype
priv struct CoverError {
  owner : UInt32
  site : @ast.NodeId
  code : @diagnostics.Code
}

///|
fn Context::remember_group(
  self : Context,
  id : @ast.NodeId,
  span : @source.Span,
) -> Unit raise ParseStop {
  if self.preserve_parens {
    return
  }
  let last = self.groups.length() - 1
  if last >= 0 && self.groups[last].id == id {
    self.groups[last] = { id, span, }
  } else {
    self.scratch_push(self.groups, { id, span, })
  }
}

///|
fn Context::group_index(
  self : Context,
  id : @ast.NodeId,
) -> Int32 raise ParseStop {
  let mut low = 0
  let mut high = self.groups.length()
  while low < high {
    self.charge(1)
    let mid = low + (high - low) / 2
    if self.groups[mid].id.raw() < id.raw() {
      low = mid + 1
    } else {
      high = mid
    }
  }
  if low < self.groups.length() && self.groups[low].id == id {
    low
  } else {
    -1
  }
}

///|
fn Context::rest_has_comma(
  self : Context,
  id : @ast.NodeId,
) -> Bool raise ParseStop {
  let mut low = 0
  let mut high = self.rest_commas.length()
  while low < high {
    self.charge(1)
    let mid = low + (high - low) / 2
    if self.rest_commas[mid].raw() < id.raw() {
      low = mid + 1
    } else {
      high = mid
    }
  }
  low < self.rest_commas.length() && self.rest_commas[low] == id
}

///|
fn Context::pattern_span(
  self : Context,
  id : @ast.NodeId,
) -> @source.Span raise {
  let index = self.group_index(id)
  if index >= 0 {
    self.groups[index].span
  } else {
    self.builder.span(id)
  }
}

///|
fn Context::pattern_error(
  self : Context,
  id : @ast.NodeId,
  binding : Bool,
  reason : String,
) -> Unit raise {
  let span = self.pattern_span(id)
  self.diagnostics.push(
    @diagnostics.Diagnostic(
      if binding {
        InvalidBindingIdentifier
      } else {
        InvalidAssignmentTarget
      },
      span,
      parameters=[Text(reason)],
    ),
  )
  self.builder.recover_node(id, span~)
}

///|
fn Context::simple_pattern_target(
  self : Context,
  id : @ast.NodeId,
) -> Bool raise {
  for current = id {
    self.charge(1)
    match self.builder.data(current) {
      Identifier(_) => break true
      MemberExpression(_, _, _, optional) => break !optional
      ParenthesizedExpression(inner) => continue inner
      _ => break false
    }
  }
}

///|
fn Context::flush_cover_errors(self : Context) -> Unit raise {
  for issue in self.cover_errors {
    self.charge(1)
    if issue.owner != @ast.NULL_NODE &&
      self.builder.kind(
        @ast.NodeId::from_index(issue.owner.reinterpret_as_int()).unwrap(),
      ) ==
      ObjectExpression &&
      self.builder.kind(issue.site) == ObjectProperty {
      self.error(issue.code, self.builder.span(issue.site))
      if issue.code == InvalidObjectProperty {
        self.builder.recover_node(issue.site)
      }
    }
  }
}
