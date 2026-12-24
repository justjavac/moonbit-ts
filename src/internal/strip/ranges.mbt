///|
/// Grammar role retained for the output planner's boundary checks.
#derive(Debug, Eq)
pub(all) enum ErasureKind {
  Annotation
  OptionalParameter
  ReceiverParameter
  TypeParameters
  TypeArguments
  AssertionSuffix
  AssertionPrefix
  NonNull
  TypeDeclaration
  ClassAbstract
  ImplementsClause
  ClassModifier
  ClassFieldMarker
  ClassTypeMember
  ModuleSpecifier
}

///|
/// An erased interval and its owning node in the same parse snapshot.
#valtype
#derive(Debug, Eq)
pub struct Erasure {
  span : @source.Span
  kind : ErasureKind
  owner : @ast.NodeId
}

///|
#derive(Debug)
pub suberror RangeError {
  SyntaxErrors
  MissingTokens
  UnrecognizedBoundary(@source.Span)
  RuntimeSyntax(@source.Span, String)
}

///|
priv struct RangePlanner {
  tree : @ast.Tree
  tokens : ArrayView[@lexer.Token]
  mut token_hint : Int32
  ranges : Array[Erasure]
  mut runtime_error : (@source.Span, String)?
}

///|
/// Preserve the first unsupported runtime construct in source order.
fn RangePlanner::reject_runtime(
  self : RangePlanner,
  span : @source.Span,
  message : String,
) -> Unit {
  if !(self.runtime_error is Some((previous, _)) && previous.start <= span.start) {
    self.runtime_error = Some((span, message))
  }
}

///|
fn RangePlanner::token_at_or_after(
  self : RangePlanner,
  offset : Int32,
) -> Int32 {
  let tokens = self.tokens
  let length = tokens.length()
  let (lo, hi) = if length > 32 {
    // AST traversal often queries neighboring offsets. Keep only bounds
    // that satisfy the same lower-bound invariant as the full search.
    let start = (self.token_hint - 16).max(0)
    let end = self.token_hint + (length - self.token_hint).min(16)
    (
      if start > 0 && tokens[start - 1].span.start < offset {
        start
      } else {
        0
      },
      if end < length && tokens[end].span.start >= offset {
        end
      } else {
        length
      },
    )
  } else {
    (0, length)
  }
  let index = for lo = lo, hi = hi; lo < hi; {
    let mid = lo + (hi - lo) / 2
    if tokens[mid].span.start < offset {
      continue mid + 1, hi
    }
    continue lo, mid
  } nobreak {
    lo
  }
  self.token_hint = index
  index
}

///|
fn RangePlanner::mark(
  self : RangePlanner,
  owner : @ast.NodeId,
  index : Int32,
  kind : @lexer.TokenKind,
) -> @source.Span raise {
  let tokens = self.tokens
  if index < 0 || index >= tokens.length() {
    raise UnrecognizedBoundary(self.tree.span(owner))
  }
  let token = tokens[index]
  if token.kind != kind {
    raise UnrecognizedBoundary(self.tree.span(owner))
  }
  token.span
}

///|
fn RangePlanner::add(
  self : RangePlanner,
  owner : @ast.NodeId,
  kind : ErasureKind,
  start : Int32,
  end : Int32,
) -> Unit raise {
  let span = self.tree.span(owner)
  if start < span.start || end <= start || end > span.end {
    // A receiver parameter owns the comma immediately following its node.
    if kind != ReceiverParameter || start != span.start || end <= span.end {
      raise UnrecognizedBoundary(span)
    }
  }
  self.ranges.push({ span: { start, end, }, kind, owner, })
}

///|
fn RangePlanner::annotation(
  self : RangePlanner,
  owner : @ast.NodeId,
  annotation : @ast.NodeId,
) -> Unit raise {
  let span = self.tree.span(annotation)
  let colon = self.mark(owner, self.token_at_or_after(span.start) - 1, Colon)
  self.add(owner, Annotation, colon.start, span.end)
}

///|
fn RangePlanner::angles(
  self : RangePlanner,
  owner : @ast.NodeId,
  items : @ast.IndexRange,
  open_index : Int32,
  kind : ErasureKind,
) -> Unit raise {
  let open = self.mark(owner, open_index, LessThan)
  let mut close_index = open_index + 1
  if items.length() > 0 {
    let last = self.tree.list_at(items, items.length() - 1)
    close_index = self.token_at_or_after(self.tree.span(last).end)
    if self.tokens.get(close_index) is Some({ kind: Comma, .. }) {
      close_index += 1
    }
  }
  let close = self.mark(owner, close_index, GreaterThan)
  self.add(owner, kind, open.start, close.end)
}

///|
fn RangePlanner::invocation(
  self : RangePlanner,
  owner : @ast.NodeId,
  operand : @ast.NodeId,
) -> Unit raise {
  if self.tree.expression_type_arguments(owner) is Some(types) {
    let mut open = self.token_at_or_after(self.tree.span(operand).end)
    if self.tokens.get(open) is Some({ kind: QuestionDot, .. }) {
      open += 1
    }
    self.angles(owner, types, open, TypeArguments)
  }
}

///|
/// Find the first token after the function's keyword and optional name.
fn RangePlanner::function_header(
  self : RangePlanner,
  id : @ast.NodeId,
  name : @ast.NodeId?,
  arrow : Bool,
) -> Int32 raise @ast.AstError {
  if name is Some(name) {
    return self.token_at_or_after(self.tree.span(name).end)
  }
  let mut index = self.token_at_or_after(self.tree.span(id).start)
  let flags = self.tree.flags(id)
  if (flags & @ast.ASYNC) != 0U {
    index += 1
  }
  if !arrow {
    index += 1
    if (flags & @ast.GENERATOR) != 0U {
      index += 1
    }
  }
  index
}

///|
fn RangePlanner::signature(
  self : RangePlanner,
  id : @ast.NodeId,
  name : @ast.NodeId?,
  types : @ast.IndexRange,
  parameters : @ast.IndexRange,
  result : @ast.NodeId?,
  arrow : Bool,
  pending : Array[@ast.NodeId],
  method_head~ : Bool = false,
) -> Unit raise {
  let open = if method_head {
    self.token_at_or_after(self.tree.span(id).start)
  } else {
    self.function_header(id, name, arrow)
  }
  if types.length() > 0 || self.tokens.get(open) is Some({ kind: LessThan, .. }) {
    self.angles(id, types, open, TypeParameters)
  }
  if result is Some(result) {
    self.annotation(id, result)
  }
  for i in 0..<parameters.length() {
    let parameter = self.tree.list_at(parameters, i)
    if (self.tree.flags(parameter) & @ast.THIS_PARAMETER) != 0U {
      let span = self.tree.span(parameter)
      if i > 0 {
        raise UnrecognizedBoundary(span)
      }
      let after = self.token_at_or_after(span.end)
      let end = if self.tokens.get(after) is Some({ kind: Comma, span, .. }) {
        span.end
      } else {
        span.end
      }
      self.add(parameter, ReceiverParameter, span.start, end)
    } else {
      pending.push(parameter)
    }
  }
}

///|
/// Use grammar roles from the reachable tree and exact, committed token spans.
pub fn plan_basic(parsed : @parser.ParseResult) -> Array[Erasure] raise {
  if parsed.has_errors() {
    raise SyntaxErrors
  }
  if !parsed.lang.is_typescript() {
    return []
  }
  let tokens = parsed.tokens()
  if tokens.is_empty() {
    raise MissingTokens
  }
  let tree = parsed.tree
  let planner : RangePlanner = {
    tree,
    tokens,
    token_hint: 0,
    ranges: [],
    runtime_error: None,
  }
  let pending = [tree.root()]
  while pending.length() > 0 {
    let last = pending.length() - 1
    let id = pending.unsafe_get(last)
    pending.truncate(last)
    let data = tree.data(id)
    match data {
      ParameterProperty(parameter) => {
        let span = tree.span(id)
        let binding = planner.token_at_or_after(tree.span(parameter).start)
        guard planner.tokens.get(binding - 1) is Some(last_modifier) else {
          raise UnrecognizedBoundary(span)
        }
        planner.reject_runtime(
          { start: span.start, end: last_modifier.span.end, },
          "parameter properties require runtime code",
        )
      }
      EnumDeclaration(_, _) => {
        let start = tree.span(id).start
        let index = planner.token_at_or_after(start)
        let end = if (tree.flags(id) & @ast.CONST_ENUM) != 0U {
          ignore(planner.mark(id, index, KwConst))
          planner.mark(id, index + 1, KwEnum).end
        } else {
          planner.mark(id, index, KwEnum).end
        }
        planner.reject_runtime({ start, end, }, "enums require runtime code")
      }
      NamespaceDeclaration(form, _, _) => {
        let span = tree.span(id)
        if type_only_namespace(tree, id) {
          planner.add(id, TypeDeclaration, span.start, span.end)
        } else {
          let kind : @lexer.TokenKind = if form == ModuleKeyword {
            KwModule
          } else {
            KwNamespace
          }
          planner.reject_runtime(
            planner.mark(id, planner.token_at_or_after(span.start), kind),
            "namespaces with runtime members require runtime code",
          )
        }
      }
      TypedMethodDefinition(key, function, _, computed, _) => {
        let span = tree.span(id)
        if tree.kind(function) == FunctionSignature {
          planner.add(id, ClassTypeMember, span.start, span.end)
          continue
        }
        let key_start = tree.span(key).start
        for
          index in planner.token_at_or_after(span.start)..<planner.token_at_or_after(
            key_start,
          ) {
          let token = planner.tokens[index]
          if token.kind is (KwPublic | KwProtected | KwPrivate | KwOverride) {
            planner.add(id, ClassModifier, token.span.start, token.span.end)
          }
        }
        if (tree.flags(id) & @ast.CLASS_OPTIONAL) != 0U {
          let index = planner.token_at_or_after(tree.span(key).end) +
            (if computed { 1 } else { 0 })
          let marker = planner.mark(id, index, QuestionMark)
          planner.add(id, ClassFieldMarker, marker.start, marker.end)
        }
        pending.push(key)
        guard tree.data(function)
          is FunctionExpression(None, types, parameters, result, body) else {
          raise UnrecognizedBoundary(span)
        }
        planner.signature(
          function,
          None,
          types,
          parameters,
          result,
          false,
          pending,
          method_head=true,
        )
        pending.push(body)
      }
      MethodDefinition(key, function, _, _, _) => {
        guard tree.data(function)
          is FunctionExpression(None, types, parameters, result, body) else {
          raise UnrecognizedBoundary(tree.span(id))
        }
        pending.push(key)
        planner.signature(
          function,
          None,
          types,
          parameters,
          result,
          false,
          pending,
          method_head=true,
        )
        pending.push(body)
      }
      ObjectProperty(key, function, form, shorthand_method, _, _) if shorthand_method ||
        form is (Get | Set) => {
        guard tree.data(function)
          is FunctionExpression(None, types, parameters, result, body) else {
          raise UnrecognizedBoundary(tree.span(id))
        }
        pending.push(key)
        planner.signature(
          function,
          None,
          types,
          parameters,
          result,
          false,
          pending,
          method_head=true,
        )
        pending.push(body)
      }
      TypedPropertyDefinition(key, annotation, value, computed, _) => {
        let flags = tree.flags(id)
        let span = tree.span(id)
        if (flags & (@ast.CLASS_DECLARE | @ast.CLASS_ABSTRACT)) != 0U {
          planner.add(id, ClassTypeMember, span.start, span.end)
          continue
        }
        if (flags & @ast.CLASS_MODIFIERS) != 0U {
          let key_start = tree.span(key).start
          let first = planner.token_at_or_after(span.start)
          let last = planner.token_at_or_after(key_start)
          for index in first..<last {
            let token = planner.tokens[index]
            if token.kind
              is (KwPublic | KwProtected | KwPrivate | KwReadonly | KwOverride) {
              planner.add(id, ClassModifier, token.span.start, token.span.end)
            }
          }
        }
        if (flags & (@ast.CLASS_OPTIONAL | @ast.CLASS_DEFINITE)) != 0U {
          let index = planner.token_at_or_after(tree.span(key).end) +
            (if computed { 1 } else { 0 })
          let kind : @lexer.TokenKind = if (flags & @ast.CLASS_OPTIONAL) != 0U {
            QuestionMark
          } else {
            LogicalNot
          }
          let marker = planner.mark(id, index, kind)
          planner.add(id, ClassFieldMarker, marker.start, marker.end)
        }
        if annotation is Some(annotation) {
          planner.annotation(id, annotation)
        }
        pending.push(key)
        if value is Some(value) {
          pending.push(value)
        }
      }
      TypeSignature(IndexSignature, _, _, _, _) => {
        let span = tree.span(id)
        planner.add(id, ClassTypeMember, span.start, span.end)
      }
      TypedClassDeclaration(name, types, heritage, interfaces, body)
      | TypedClassExpression(name, types, heritage, interfaces, body) => {
        let span = tree.span(id)
        let mut class_index = planner.token_at_or_after(span.start)
        if (tree.flags(id) & @ast.ABSTRACT_CLASS) != 0U {
          let prefix = planner.mark(id, class_index, KwAbstract)
          planner.add(id, ClassAbstract, prefix.start, prefix.end)
          class_index += 1
        }
        let open = if name is Some(name) {
          pending.push(name)
          planner.token_at_or_after(tree.span(name).end)
        } else {
          class_index + 1
        }
        if planner.tokens.get(open) is Some({ kind: LessThan, .. }) {
          planner.angles(id, types, open, TypeParameters)
        }
        if heritage is Some(heritage) {
          pending.push(heritage)
        }
        if interfaces.length() > 0 {
          let first = tree.list_at(interfaces, 0)
          let last = tree.list_at(interfaces, interfaces.length() - 1)
          let index = planner.token_at_or_after(tree.span(first).start) - 1
          let marker = planner.mark(id, index, KwImplements)
          let mut end = tree.span(last).end
          if planner.tokens.get(planner.token_at_or_after(end))
            is Some({ kind: Comma, span, .. }) {
            end = span.end
          }
          planner.add(id, ImplementsClause, marker.start, end)
        }
        pending.push(body)
      }
      TypeAliasDeclaration(_, _, _)
      | InterfaceDeclaration(_, _, _, _)
      | FunctionSignature(_, _, _, _)
      | AmbientDeclaration(_) => {
        let span = tree.span(id)
        planner.add(id, TypeDeclaration, span.start, span.end)
      }
      ImportEqualsDeclaration(binding, _) => {
        let marker = planner.token_at_or_after(tree.span(binding).end)
        planner.reject_runtime(
          planner.mark(id, marker, Equals),
          "TypeScript import equals declarations",
        )
      }
      ExportEqualsDeclaration(_) => {
        let marker = planner.token_at_or_after(tree.span(id).start) + 1
        planner.reject_runtime(
          planner.mark(id, marker, Equals),
          "TypeScript export equals declarations",
        )
      }
      ImportDeclaration(specifiers, _, _)
      | ExportNamedDeclaration(Absent, specifiers, _, _) =>
        if module_type_only(tree, id) {
          let span = tree.span(id)
          planner.add(id, TypeDeclaration, span.start, span.end)
        } else {
          planner.module_specifiers(id, specifiers)
        }
      ExportAllDeclaration(_, _, _) if module_type_only(tree, id) => {
        let span = tree.span(id)
        planner.add(id, TypeDeclaration, span.start, span.end)
      }
      ExportNamedDeclaration(Present(child), _, _, _)
      | ExportDefaultDeclaration(child) if is_type_declaration(tree, child) => {
        let span = tree.span(id)
        planner.add(id, TypeDeclaration, span.start, span.end)
      }
      TypedVariableDeclarator(binding, annotation, value) => {
        planner.annotation(id, annotation)
        pending.push(binding)
        if value is Some(value) {
          pending.push(value)
        }
      }
      TypedParameter(binding, annotation, value) => {
        if (tree.flags(id) & @ast.PARAMETER_OPTIONAL) != 0U {
          let index = planner.token_at_or_after(tree.span(binding).end)
          let mark = planner.mark(id, index, QuestionMark)
          planner.add(id, OptionalParameter, mark.start, mark.end)
        }
        if annotation is Some(annotation) {
          planner.annotation(id, annotation)
        }
        pending.push(binding)
        if value is Some(value) {
          pending.push(value)
        }
      }
      FunctionDeclaration(name, types, parameters, result, body)
      | FunctionExpression(name, types, parameters, result, body) => {
        planner.signature(id, name, types, parameters, result, false, pending)
        pending.push(body)
      }
      ArrowFunctionExpression(types, parameters, result, body, _) => {
        planner.signature(id, None, types, parameters, result, true, pending)
        pending.push(body)
      }
      AsExpression(operand, annotation)
      | SatisfiesExpression(operand, annotation) => {
        let span = tree.span(annotation)
        let index = planner.token_at_or_after(span.start) - 1
        let kind : @lexer.TokenKind = if tree.kind(id) == AsExpression {
          KwAs
        } else {
          KwSatisfies
        }
        let marker = planner.mark(id, index, kind)
        planner.add(id, AssertionSuffix, marker.start, span.end)
        pending.push(operand)
      }
      TypeAssertionExpression(operand, annotation) => {
        let index = planner.token_at_or_after(tree.span(annotation).end)
        let close = planner.mark(id, index, GreaterThan)
        planner.add(id, AssertionPrefix, tree.span(id).start, close.end)
        pending.push(operand)
      }
      NonNullExpression(operand) => {
        let end = tree.span(id).end
        let index = planner.token_at_or_after(end) - 1
        let marker = planner.mark(id, index, LogicalNot)
        planner.add(id, NonNull, marker.start, marker.end)
        pending.push(operand)
      }
      InstantiationExpression(operand, _) => {
        planner.invocation(id, operand)
        pending.push(operand)
      }
      CallExpression(operand, arguments, _)
      | NewExpression(operand, arguments, _) => {
        planner.invocation(id, operand)
        pending.push(operand)
        for i in 0..<arguments.length() {
          pending.push(tree.list_at(arguments, i))
        }
      }
      TaggedTemplateExpression(operand, template) => {
        planner.invocation(id, operand)
        pending.push(operand)
        pending.push(template)
      }
      JsxOpening(Some(name), attributes) => {
        if tree.jsx_type_arguments(id) is Some(types) {
          let open = planner.token_at_or_after(tree.span(name).end)
          planner.angles(id, types, open, TypeArguments)
        }
        for i in 0..<attributes.length() {
          pending.push(tree.list_at(attributes, i))
        }
      }
      _ => push_children(tree, id, data, pending)
    }
  }
  if planner.runtime_error is Some((span, message)) {
    raise RuntimeSyntax(span, message)
  }
  planner.ranges.sort_by((left, right) => {
    left.span.start.compare(right.span.start)
  })
  let mut frontier = 0
  for range in planner.ranges {
    if range.span.start < frontier || range.span.end > parsed.source().length() {
      raise UnrecognizedBoundary(range.span)
    }
    frontier = range.span.end
  }
  planner.ranges
}
