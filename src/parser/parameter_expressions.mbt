///|
/// Check expression islands after an ordinary cover becomes an arrow header.
///
/// The cover used its caller's expression frame, so Await/Yield can already be
/// AST operators. Nested functions and arrows own their parameter/body checks
/// and are skipped at the boundary. Class heritage remains in the caller's
/// expression frame and must be visited. No child arrays or whole-table scans are used.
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
    ClassDeclaration(_, super_class, _) | ClassExpression(_, super_class, _) =>
      if super_class is Some(super_class) {
        self.check_parameter_expressions(super_class)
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
