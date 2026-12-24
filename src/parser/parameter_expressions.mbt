///|
/// Check expression islands after an ordinary cover becomes an arrow header.
///
/// The cover used its caller's expression frame, so Await/Yield can already be
/// AST operators. Nested functions and arrows own their parameter/body checks
/// and are skipped at the boundary. Class heritage and computed keys remain in
/// the caller's frame, while field initializers own theirs. No child arrays or
/// whole-table scans are used.
fn Context::check_parameter_expressions(
  self : Context,
  id : @ast.NodeId,
) -> Unit raise {
  self.enter()
  self.charge(1)
  match self.builder.data(id) {
    AwaitExpression(argument) => {
      self.error(AwaitInParameters, self.builder.span(id))
      self.check_parameter_expressions(argument)
    }
    YieldExpression(argument, _) => {
      self.error(YieldInParameters, self.builder.span(id))
      if argument is Some(argument) {
        self.check_parameter_expressions(argument)
      }
    }
    ParenthesizedExpression(argument)
    | UnaryExpression(argument, _)
    | UpdateExpression(argument, _, _)
    | ChainExpression(argument)
    | SpreadElement(argument)
    | RestElement(argument) => self.check_parameter_expressions(argument)
    BinaryExpression(left, right, _)
    | LogicalExpression(left, right, _)
    | AssignmentExpression(left, right, _)
    | AssignmentPattern(left, right)
    | MemberExpression(left, right, _, _)
    | ObjectProperty(left, right, _, _, _, _)
    | PatternProperty(left, right, _, _)
    | TaggedTemplateExpression(left, right) => {
      self.check_parameter_expressions(left)
      self.check_parameter_expressions(right)
    }
    ConditionalExpression(condition, consequent, alternate) => {
      self.check_parameter_expressions(condition)
      self.check_parameter_expressions(consequent)
      self.check_parameter_expressions(alternate)
    }
    CallExpression(callee, arguments, _)
    | NewExpression(callee, arguments, _) => {
      self.check_parameter_expressions(callee)
      for index in 0..<arguments.length() {
        self.check_parameter_expressions(self.builder.list_at(arguments, index))
      }
    }
    ImportExpression(source, options) => {
      self.check_parameter_expressions(source)
      if options is Some(options) {
        self.check_parameter_expressions(options)
      }
    }
    ClassDeclaration(_, super_class, body)
    | ClassExpression(_, super_class, body)
    | TypedClassDeclaration(_, _, super_class, _, body)
    | TypedClassExpression(_, _, super_class, _, body) => {
      if super_class is Some(super_class) {
        self.check_parameter_expressions(super_class)
      }
      guard self.builder.data(body) is ClassBody(members) else {
        raise @ast.AstError::InvalidPayload
      }
      for index in 0..<members.length() {
        self.charge(1)
        match self.builder.data(self.builder.list_at(members, index)) {
          PropertyDefinition(key, _, true, _)
          | TypedPropertyDefinition(key, _, _, true, _)
          | MethodDefinition(key, _, _, true, _) =>
            self.check_parameter_expressions(key)
          TypedMethodDefinition(key, fn_id, _, true, _) if self.builder.kind(
              fn_id,
            ) ==
            FunctionExpression => self.check_parameter_expressions(key)
          _ => ()
        }
      }
    }
    SequenceExpression(items)
    | ArrayExpression(items)
    | ObjectExpression(items)
    | ArrayPattern(items)
    | ObjectPattern(items)
    | TemplateLiteral(_, items) =>
      for index in 0..<items.length() {
        self.check_parameter_expressions(self.builder.list_at(items, index))
      }
    _ => ()
  }
  self.leave()
}
