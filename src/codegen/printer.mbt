///|
/// Bounded native byte output, with comments consumed in source order.
priv struct Printer {
  tree : @ast.Tree
  bytes : BytesView
  output : @buffer.Buffer
  comments : ArrayView[@lexer.Comment]
  compact : Bool
  max_output : Int32
  max_depth : Int32
  mut comment_index : Int32
  mut indent_level : Int32
  mut depth : Int32
  mut line_start : Bool
}

///|
/// Append a contiguous byte slice, checking output size before addition.
fn Printer::write(
  self : Printer,
  bytes : BytesView,
) -> Unit raise @ast.AstError {
  if bytes.length() > self.max_output - self.output.length() {
    raise CapacityLimit
  }
  self.output.write_bytes(bytes)
  if bytes.length() > 0 {
    self.line_start = bytes[bytes.length() - 1] == b'\n'
  }
}

///|
/// Add a canonical line break only when one has not already been emitted.
fn Printer::newline(self : Printer) -> Unit raise @ast.AstError {
  if !self.line_start {
    self.write(b"\n")
  }
}

///|
/// Emit indentation lazily, including after an inline line comment.
fn Printer::indent(self : Printer) -> Unit raise @ast.AstError {
  if !self.compact && self.line_start {
    for _ in 0..<self.indent_level {
      self.write(b"  ")
    }
  }
}

///|
/// Emit retained comments before an offset, preserving mandatory line breaks.
fn Printer::comments_before(
  self : Printer,
  offset : Int32,
) -> Unit raise @ast.AstError {
  for ;; {
    if self.comment_index >= self.comments.length() {
      break
    }
    let comment = self.comments[self.comment_index]
    if comment.span.start >= offset {
      break
    }
    if !comment.span.is_valid() || comment.span.end > self.bytes.length() {
      raise InvalidSpan(comment.span)
    }
    self.indent()
    let raw = self.bytes[comment.span.start:comment.span.end]
    if self.output.length() > 0 &&
      self.output.view()[self.output.length() - 1] == b'/' {
      self.write(b" ")
    }
    self.write(raw)
    match comment.kind {
      Line | Hashbang => self.newline()
      Block => if !self.compact { self.write(b" ") }
    }
    self.comment_index += 1
  }
}

///|
/// Enter a bounded recursive print production.
fn Printer::enter(self : Printer) -> Unit raise @ast.AstError {
  if self.depth >= self.max_depth {
    raise CapacityLimit
  }
  self.depth += 1
}

///|
/// Print a supported expression using the same precedence as the parser.
fn Printer::expression(
  self : Printer,
  id : @ast.NodeId,
  parent : Int32,
  leading~ : Bool = false,
) -> Unit raise @ast.AstError {
  self.enter()
  let span = self.tree.span(id)
  self.comments_before(span.start)
  self.indent()
  match self.tree.data(id) {
    Identifier(_)
    | NumericLiteral(_)
    | StringLiteral(_)
    | BigIntLiteral(_)
    | PrivateIdentifier(_)
    | RegExpLiteral(_, _) => {
      let raw = self.tree.raw_text(id)
      if raw.length() > 0 &&
        raw[0] == b'/' &&
        self.output.length() > 0 &&
        self.output.view()[self.output.length() - 1] == b'/' {
        self.write(b" ")
      }
      self.write(raw)
    }
    BooleanLiteral(value) => self.write(if value { b"true" } else { b"false" })
    NullLiteral => self.write(b"null")
    ThisExpression => self.write(b"this")
    SuperExpression => self.write(b"super")
    ClassExpression(name, super_class, body) =>
      self.class_definition(name, super_class, body, require_name=false)
    ArrowFunctionExpression(types, parameters, return_type, body, expression) =>
      self.arrow(id, types, parameters, return_type, body, expression, parent)
    FunctionExpression(name, types, parameters, return_type, body) => {
      let parens = 18 < parent
      if parens {
        self.write(b"(")
      }
      self.function(
        id,
        name,
        types,
        parameters,
        return_type,
        body,
        require_name=false,
      )
      if parens {
        self.comments_before(span.end)
        self.write(b")")
      }
    }
    ParenthesizedExpression(inner) => {
      self.write(b"(")
      self.expression(inner, 0)
      self.comments_before(span.end)
      self.write(b")")
    }
    BinaryExpression(left, right, operator) => {
      let precedence = operator.precedence()
      let parens = precedence < parent
      if parens {
        self.write(b"(")
      }
      let right_associative = operator.is_right_associative()
      if operator == Exponent &&
        self.tree.data(left) is (UnaryExpression(_, _) | AwaitExpression(_)) {
        self.grouped(left)
      } else {
        self.expression(
          left,
          precedence + (if right_associative { 1 } else { 0 }),
          leading=leading && !parens,
        )
      }
      let spaced = !self.compact || operator.is_word()
      if spaced {
        self.write(b" ")
      }
      self.operator(operator)
      if spaced {
        self.write(b" ")
      }
      self.expression(
        right,
        precedence + (if right_associative { 0 } else { 1 }),
      )
      if parens {
        self.comments_before(span.end)
        self.write(b")")
      }
    }
    LogicalExpression(left, right, operator) => {
      let precedence = operator.precedence()
      let parens = precedence < parent
      if parens {
        self.write(b"(")
      }
      self.logical_child(left, operator, precedence, leading=leading && !parens)
      if !self.compact {
        self.write(b" ")
      }
      self.operator(operator)
      if !self.compact {
        self.write(b" ")
      }
      self.logical_child(right, operator, precedence + 1)
      if parens {
        self.comments_before(span.end)
        self.write(b")")
      }
    }
    UnaryExpression(argument, operator) => {
      let parens = operator.precedence() < parent
      if parens {
        self.write(b"(")
      }
      self.operator(operator)
      if operator.is_word() {
        self.write(b" ")
      }
      self.expression(argument, operator.precedence())
      if parens {
        self.comments_before(span.end)
        self.write(b")")
      }
    }
    AwaitExpression(argument) =>
      self.await_expression(argument, span.end, parent)
    YieldExpression(argument, delegate) =>
      self.yield_expression(argument, delegate, span.end, parent)
    UpdateExpression(argument, operator, prefix) => {
      if !self.assignment_target(argument) {
        raise InvalidPayload
      }
      let parens = operator.precedence() < parent
      if parens {
        self.write(b"(")
      }
      if prefix {
        self.operator(operator)
      }
      self.expression(argument, operator.precedence())
      if !prefix {
        self.comments_before(span.end)
        self.operator(operator)
      }
      if parens {
        self.write(b")")
      }
    }
    AssignmentExpression(left, right, operator) => {
      let pattern = self.tree.kind(left) is (ArrayPattern | ObjectPattern)
      if (pattern && operator != Assign) ||
        (!pattern && !self.assignment_target(left)) {
        raise InvalidPayload
      }
      let precedence = operator.precedence()
      let parens = precedence < parent
      if parens {
        self.write(b"(")
      }
      self.expression(left, precedence + 1, leading=leading && !parens)
      if !self.compact {
        self.write(b" ")
      }
      self.operator(operator)
      if !self.compact {
        self.write(b" ")
      }
      self.expression(right, precedence)
      if parens {
        self.comments_before(span.end)
        self.write(b")")
      }
    }
    ConditionalExpression(condition, consequent, alternate) =>
      self.conditional(
        condition,
        consequent,
        alternate,
        span.end,
        parent,
        leading~,
      )
    SequenceExpression(expressions) =>
      self.sequence(expressions, span.end, parent, leading~)
    MemberExpression(object_node, property, computed, optional) => {
      let parens = 17 < parent
      if parens {
        self.write(b"(")
      }
      if !computed && self.tree.data(object_node) is NumericLiteral(_) {
        self.grouped(object_node)
      } else {
        self.postfix_base(object_node, leading=leading && !parens)
      }
      if optional {
        self.write(b"?.")
      } else if !computed {
        self.write(b".")
      }
      if computed {
        self.write(b"[")
        self.expression(property, 0)
        self.comments_before(span.end)
        self.write(b"]")
      } else {
        self.expression(property, 0)
      }
      if parens {
        self.write(b")")
      }
    }
    CallExpression(callee, arguments, optional) => {
      let parens = 17 < parent
      if parens {
        self.write(b"(")
      }
      self.postfix_base(callee, leading=leading && !parens)
      if optional {
        self.write(b"?.")
      }
      self.arguments(arguments, span.end)
      if parens {
        self.write(b")")
      }
    }
    NewExpression(callee, arguments, has_arguments) => {
      let precedence = if has_arguments { 17 } else { 16 }
      let parens = precedence < parent
      if parens {
        self.write(b"(")
      }
      self.write(b"new ")
      if self.constructor_group(callee, has_arguments) {
        self.grouped(callee)
      } else {
        self.expression(callee, precedence)
      }
      if has_arguments {
        self.arguments(arguments, span.end)
      }
      if parens {
        self.write(b")")
      }
    }
    ChainExpression(inner) => self.expression(inner, parent, leading~)
    SpreadElement(argument) => {
      self.write(b"...")
      self.expression(argument, 2)
    }
    RestElement(argument) => {
      self.write(b"...")
      self.expression(argument, 2)
    }
    AssignmentPattern(left, right) =>
      self.pattern_default(left, right, span.end, parent)
    ImportExpression(source, options) => {
      self.write(b"import(")
      self.expression(source, 2)
      if options is Some(options) {
        self.write(if self.compact { b"," } else { b", " })
        self.expression(options, 2)
      }
      self.comments_before(span.end)
      self.write(b")")
    }
    MetaProperty(meta, property) => {
      self.expression(meta, 0)
      self.write(b".")
      self.expression(property, 0)
    }
    ArrayExpression(elements) => self.array(elements, span.end)
    ArrayPattern(elements) => self.array(elements, span.end)
    ObjectExpression(properties) => self.object(properties, span.end)
    ObjectPattern(properties) => self.pattern_object(properties, span.end)
    TemplateLiteral(_, _) => self.template(id, false)
    TaggedTemplateExpression(tag, quasi) => {
      let parens = 17 < parent
      if parens {
        self.write(b"(")
      }
      self.postfix_base(tag, leading=leading && !parens)
      self.template(quasi, true)
      if parens {
        self.write(b")")
      }
    }
    _ => raise InvalidPayload
  }
  self.depth -= 1
}

///|
/// Emit one argument range, including spread, without a temporary child array.
fn Printer::arguments(
  self : Printer,
  arguments : @ast.IndexRange,
  end : Int32,
) -> Unit raise @ast.AstError {
  self.write(b"(")
  for i in 0..<arguments.length() {
    if i > 0 {
      self.write(if self.compact { b"," } else { b", " })
    }
    self.expression(self.tree.list_at(arguments, i), 2)
  }
  self.comments_before(end)
  self.write(b")")
}

///|
/// A completed chain used as a postfix base requires a grouping boundary.
/// A leading object literal needs grouping at a statement/arrow body prefix;
/// other expression positions keep the original MemberExpression structure.
fn Printer::postfix_base(
  self : Printer,
  id : @ast.NodeId,
  leading~ : Bool = false,
) -> Unit raise @ast.AstError {
  if self.tree.kind(id) == ChainExpression ||
    (leading && self.tree.kind(id) == ObjectExpression) {
    self.grouped(id)
  } else {
    self.expression(id, 17, leading~)
  }
}

///|
/// Bare call/import heads cannot be reinterpreted as constructor arguments.
fn Printer::constructor_group(
  self : Printer,
  id : @ast.NodeId,
  has_arguments : Bool,
) -> Bool raise @ast.AstError {
  for current = id {
    match self.tree.data(current) {
      MemberExpression(object_node, _, _, _) => continue object_node
      TaggedTemplateExpression(tag, _) => continue tag
      CallExpression(_, _, _) | ImportExpression(_, _) => break true
      ChainExpression(_) => break current == id
      NewExpression(_, _, false) => break has_arguments
      _ => break false
    }
  }
}

///|
/// Write operator bytes without converting every node into a String.
fn Printer::operator(
  self : Printer,
  operator : @ast.Operator,
) -> Unit raise @ast.AstError {
  let bytes = operator.bytes()
  if self.output.length() > 0 && bytes.length() > 0 {
    let previous = self.output.view()[self.output.length() - 1]
    let first = bytes[0]
    if (previous == b'+' && first == b'+') ||
      (previous == b'-' && first == b'-') ||
      (previous == b'/' && (first == b'/' || first == b'*')) {
      self.write(b" ")
    }
  }
  self.write(bytes)
}

///|
/// Restore grammar-required grouping even when parenthesis nodes were omitted.
fn Printer::grouped(
  self : Printer,
  id : @ast.NodeId,
) -> Unit raise @ast.AstError {
  self.write(b"(")
  self.expression(id, 0)
  self.comments_before(self.tree.span(id).end)
  self.write(b")")
}

///|
/// Nullish/logical mixing requires grouping independently of binding strength.
fn Printer::logical_child(
  self : Printer,
  id : @ast.NodeId,
  parent : @ast.Operator,
  precedence : Int32,
  leading~ : Bool = false,
) -> Unit raise @ast.AstError {
  let mixed = match self.tree.data(id) {
    LogicalExpression(_, _, child) => (parent == Nullish) != (child == Nullish)
    _ => false
  }
  if mixed {
    self.grouped(id)
  } else {
    self.expression(id, precedence, leading~)
  }
}

///|
/// Check the initial assignment-target subset without recursive helper calls.
fn Printer::assignment_target(
  self : Printer,
  id : @ast.NodeId,
) -> Bool raise @ast.AstError {
  let mut has_member = false
  for current = id {
    match self.tree.data(current) {
      Identifier(_) => break true
      ParenthesizedExpression(inner) => {
        if has_member {
          break true
        }
        if inner.raw() >= current.raw() {
          raise InvalidNode(inner)
        }
        continue inner
      }
      MemberExpression(object_node, _, _, optional) => {
        if optional {
          break false
        }
        has_member = true
        continue object_node
      }
      _ => break has_member
    }
  }
}

///|
/// Print one declaration, validating the initial binding role.
fn Printer::declaration(
  self : Printer,
  id : @ast.NodeId,
  require_initializer : Bool,
  no_in~ : Bool = false,
  allow_missing_pattern~ : Bool = false,
  resource~ : Bool = false,
) -> Unit raise @ast.AstError {
  let span = self.tree.span(id)
  self.comments_before(span.start)
  match self.tree.data(id) {
    VariableDeclarator(binding, initializer) => {
      if resource && self.tree.kind(binding) != Identifier {
        raise InvalidPayload
      }
      if initializer is None &&
        (
          require_initializer ||
          (
            !allow_missing_pattern &&
            self.tree.kind(binding) is (ArrayPattern | ObjectPattern)
          )
        ) {
        raise InvalidPayload
      }
      if !self.binding_target(binding, 128 - self.depth) {
        raise InvalidPayload
      }
      self.expression(binding, 0)
      if initializer is Some(value) {
        self.write(if self.compact { b"=" } else { b" = " })
        if no_in && self.outer_in(value) {
          self.grouped(value)
        } else {
          self.expression(value, 2)
        }
      }
    }
    _ => raise InvalidPayload
  }
}

///|
/// Print one supported statement; unsupported or recovery nodes fail explicitly.
fn Printer::statement(
  self : Printer,
  id : @ast.NodeId,
  prologue~ : Bool = false,
  function_body~ : Bool = false,
  modules~ : Bool = false,
) -> Unit raise @ast.AstError {
  self.enter()
  let span = self.tree.span(id)
  if (self.tree.flags(id) & @ast.RECOVERED) != 0U {
    raise InvalidPayload
  }
  self.comments_before(span.start)
  self.indent()
  match self.tree.data(id) {
    ImportDeclaration(_, _, _) => {
      if !modules {
        raise InvalidPayload
      }
      self.import_declaration(id)
    }
    ExportNamedDeclaration(_, _, _, _)
    | ExportDefaultDeclaration(_)
    | ExportAllDeclaration(_, _, _) => {
      if !modules {
        raise InvalidPayload
      }
      self.export_statement(id)
    }
    VariableStatement(_, _) => {
      self.variable_header(id, require_initializer=true, no_in=false)
      self.comments_before(span.end)
      self.write(b";")
    }
    ExpressionStatement(expression) => {
      if self.statement_needs_grouping(expression) ||
        (
          prologue &&
          self.tree.kind(expression) == StringLiteral &&
          (self.tree.flags(id) & @ast.DIRECTIVE) == 0U
        ) {
        self.grouped(expression)
      } else {
        self.expression(expression, 0, leading=true)
      }
      self.comments_before(span.end)
      self.write(b";")
    }
    EmptyStatement => self.write(b";")
    ReturnStatement(argument) => {
      self.write(b"return")
      if argument is Some(argument) {
        self.write(b" ")
        self.expression(argument, 1)
      }
      self.comments_before(span.end)
      self.write(b";")
    }
    Block(body) => {
      self.write(b"{")
      if !self.compact {
        self.newline()
      }
      self.indent_level += 1
      let mut prologue = function_body
      for i in 0..<body.length() {
        let child = self.tree.list_at(body, i)
        self.statement(child, prologue~)
        prologue = prologue && (self.tree.flags(child) & @ast.DIRECTIVE) != 0U
        if !self.compact {
          self.newline()
        }
      }
      self.comments_before(span.end)
      self.indent_level -= 1
      self.indent()
      self.write(b"}")
    }
    ClassDeclaration(name, super_class, body) =>
      self.class_definition(name, super_class, body, require_name=true)
    FunctionDeclaration(name, types, parameters, return_type, body) =>
      self.function(
        id,
        name,
        types,
        parameters,
        return_type,
        body,
        require_name=true,
      )
    IfStatement(_, _, _)
    | WhileStatement(_, _)
    | DoWhileStatement(_, _)
    | ForStatement(_, _, _, _)
    | ForInStatement(_, _, _)
    | ForOfStatement(_, _, _, _) => self.control_statement(id)
    SwitchStatement(_, _) => self.switch_statement(id)
    TryStatement(_, _, _) => self.try_statement(id)
    BreakStatement(_) | ContinueStatement(_) => self.jump_statement(id)
    WithStatement(_, _)
    | ThrowStatement(_)
    | LabeledStatement(_, _)
    | DebuggerStatement => self.other_statement(id)
    _ => raise InvalidPayload
  }
  self.depth -= 1
}

///|
/// Print the current native JS subset into a contiguous byte buffer.
///
/// Source text and comments remain byte slices. Arithmetic grouping, assignment
/// associativity and mandatory comment line breaks are preserved. Error/TS
/// and recovered statement payloads are rejected; TS transpilation is separate.
/// Limits bound arbitrary builder graphs and output growth.
pub fn print(
  tree : @ast.Tree,
  comments~ : ArrayView[@lexer.Comment] = [],
  compact~ : Bool = false,
  max_output~ : Int32 = 64_000_000,
  max_depth~ : Int32 = 512,
) -> Bytes raise @ast.AstError {
  if max_output < 0 || max_depth < 1 {
    raise CapacityLimit
  }
  let printer : Printer = {
    tree,
    bytes: tree.source().bytes(),
    output: @buffer.Buffer(capacity=tree.source().length().min(max_output)),
    comments,
    compact,
    max_output,
    max_depth,
    comment_index: 0,
    indent_level: 0,
    depth: 0,
    line_start: true,
  }
  let mut previous = -1
  for comment in comments {
    if comment.span.start < previous ||
      !comment.span.is_valid() ||
      comment.span.end > printer.bytes.length() {
      raise InvalidSpan(comment.span)
    }
    previous = comment.span.end
  }
  guard tree.data(tree.root()) is Program(body, lang, source_type) else {
    raise InvalidRoot
  }
  if lang != JavaScript {
    raise InvalidPayload
  }
  let mut prologue = true
  for i in 0..<body.length() {
    let child = tree.list_at(body, i)
    printer.statement(child, prologue~, modules=source_type == Module)
    prologue = prologue && (tree.flags(child) & @ast.DIRECTIVE) != 0U
    if !compact {
      printer.newline()
    }
  }
  printer.comments_before(printer.bytes.length())
  printer.output.to_bytes()
}
