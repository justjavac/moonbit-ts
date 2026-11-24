///|
/// Version of the compact native node/field schema.
pub const SCHEMA_VERSION : UInt32 = 19U

///|
/// Number of stable node kinds in the current native schema.
pub const NODE_KIND_COUNT : Int32 = 81

///|
/// Node flags packed above the stable 16-bit kind ID.
pub const SYNTHETIC : UInt32 = 1U

///|
/// Marks a node produced by syntax recovery.
pub const RECOVERED : UInt32 = 2U

///|
/// Marks an asynchronous function in this schema.
pub const ASYNC : UInt32 = 4U

///|
/// Marks a generator function in this schema.
pub const GENERATOR : UInt32 = 8U

///|
/// Numeric raw spelling uses the Annex B legacy octal production.
pub const LEGACY_OCTAL_NUMBER : UInt32 = 16U

///|
/// Numeric raw spelling uses an Annex B leading-zero non-octal decimal.
pub const LEGACY_NON_OCTAL_NUMBER : UInt32 = 32U

///|
/// Raw string spelling contains an Annex B octal escape.
pub const LEGACY_OCTAL_STRING_ESCAPE : UInt32 = 64U

///|
/// Raw string spelling contains an Annex B non-octal decimal escape.
pub const LEGACY_NON_OCTAL_STRING_ESCAPE : UInt32 = 128U

///|
/// A CallExpression uses an optional link before its argument list.
pub const OPTIONAL_CALL : UInt32 = 256U

///|
/// A NewExpression explicitly includes an argument list, even when empty.
pub const NEW_WITH_ARGUMENTS : UInt32 = 512U

///|
/// A ForOfStatement carries the await syntax bit independently of functions.
pub const FOR_AWAIT : UInt32 = 1024U

///|
/// An ExpressionStatement belongs to an actual directive prologue.
pub const DIRECTIVE : UInt32 = 2048U

///|
/// An unescaped use-strict directive, always combined with DIRECTIVE.
pub const USE_STRICT_DIRECTIVE : UInt32 = 4096U

///|
/// ArrowFunctionExpression has an expression body rather than a Block.
pub const ARROW_EXPRESSION_BODY : UInt32 = 8192U

///|
/// Stable semantic kinds, independent of compiler-generated enum tags.
#derive(Debug, Eq, Hash)
pub(all) enum NodeKind {
  Program
  Identifier
  NumericLiteral
  StringLiteral
  BinaryExpression
  AssignmentExpression
  ParenthesizedExpression
  VariableDeclarator
  VariableStatement
  ExpressionStatement
  Block
  FunctionDeclaration
  ReturnStatement
  EmptyStatement
  ErrorNode
  CallExpression
  BooleanLiteral
  NullLiteral
  BigIntLiteral
  RegExpLiteral
  ThisExpression
  SuperExpression
  UnaryExpression
  UpdateExpression
  LogicalExpression
  ConditionalExpression
  SequenceExpression
  MemberExpression
  NewExpression
  ChainExpression
  ArrayExpression
  ArrayHole
  ObjectExpression
  ObjectProperty
  SpreadElement
  TemplateLiteral
  TemplateElement
  TaggedTemplateExpression
  ImportExpression
  MetaProperty
  PrivateIdentifier
  IfStatement
  WhileStatement
  DoWhileStatement
  ForStatement
  ForInStatement
  ForOfStatement
  SwitchStatement
  SwitchCase
  TryStatement
  CatchClause
  WithStatement
  ThrowStatement
  BreakStatement
  ContinueStatement
  LabeledStatement
  DebuggerStatement
  ArrayPattern
  ObjectPattern
  RestElement
  AssignmentPattern
  PatternProperty
  FunctionExpression
  ArrowFunctionExpression
  AwaitExpression
  YieldExpression
  ClassDeclaration
  ClassExpression
  ClassBody
  PropertyDefinition
  MethodDefinition
  StaticBlock
  ImportDeclaration
  ImportDefaultSpecifier
  ImportNamespaceSpecifier
  ImportSpecifier
  ImportAttribute
  ExportNamedDeclaration
  ExportDefaultDeclaration
  ExportAllDeclaration
  ExportSpecifier
}

///|
/// Read the explicitly assigned schema ID; zero is not a node kind.
pub fn NodeKind::id(self : NodeKind) -> UInt32 {
  match self {
    Program => 1U
    Identifier => 2U
    NumericLiteral => 3U
    StringLiteral => 4U
    BinaryExpression => 5U
    AssignmentExpression => 6U
    ParenthesizedExpression => 7U
    VariableDeclarator => 8U
    VariableStatement => 9U
    ExpressionStatement => 10U
    Block => 11U
    FunctionDeclaration => 12U
    ReturnStatement => 13U
    EmptyStatement => 14U
    ErrorNode => 15U
    CallExpression => 16U
    BooleanLiteral => 17U
    NullLiteral => 18U
    BigIntLiteral => 19U
    RegExpLiteral => 20U
    ThisExpression => 21U
    SuperExpression => 22U
    UnaryExpression => 23U
    UpdateExpression => 24U
    LogicalExpression => 25U
    ConditionalExpression => 26U
    SequenceExpression => 27U
    MemberExpression => 28U
    NewExpression => 29U
    ChainExpression => 30U
    ArrayExpression => 31U
    ArrayHole => 32U
    ObjectExpression => 33U
    ObjectProperty => 34U
    SpreadElement => 35U
    TemplateLiteral => 36U
    TemplateElement => 37U
    TaggedTemplateExpression => 38U
    ImportExpression => 39U
    MetaProperty => 40U
    PrivateIdentifier => 41U
    IfStatement => 42U
    WhileStatement => 43U
    DoWhileStatement => 44U
    ForStatement => 45U
    ForInStatement => 46U
    ForOfStatement => 47U
    SwitchStatement => 48U
    SwitchCase => 49U
    TryStatement => 50U
    CatchClause => 51U
    WithStatement => 52U
    ThrowStatement => 53U
    BreakStatement => 54U
    ContinueStatement => 55U
    LabeledStatement => 56U
    DebuggerStatement => 57U
    ArrayPattern => 58U
    ObjectPattern => 59U
    RestElement => 60U
    AssignmentPattern => 61U
    PatternProperty => 62U
    FunctionExpression => 63U
    ArrowFunctionExpression => 64U
    AwaitExpression => 65U
    YieldExpression => 66U
    ClassDeclaration => 67U
    ClassExpression => 68U
    ClassBody => 69U
    PropertyDefinition => 70U
    MethodDefinition => 71U
    StaticBlock => 72U
    ImportDeclaration => 73U
    ImportDefaultSpecifier => 74U
    ImportNamespaceSpecifier => 75U
    ImportSpecifier => 76U
    ImportAttribute => 77U
    ExportNamedDeclaration => 78U
    ExportDefaultDeclaration => 79U
    ExportAllDeclaration => 80U
    ExportSpecifier => 81U
  }
}

///|
/// Reject unknown kind IDs from caches or other untrusted inputs.
pub fn NodeKind::from_id(id : UInt32) -> NodeKind? {
  match id {
    1U => Some(Program)
    2U => Some(Identifier)
    3U => Some(NumericLiteral)
    4U => Some(StringLiteral)
    5U => Some(BinaryExpression)
    6U => Some(AssignmentExpression)
    7U => Some(ParenthesizedExpression)
    8U => Some(VariableDeclarator)
    9U => Some(VariableStatement)
    10U => Some(ExpressionStatement)
    11U => Some(Block)
    12U => Some(FunctionDeclaration)
    13U => Some(ReturnStatement)
    14U => Some(EmptyStatement)
    15U => Some(ErrorNode)
    16U => Some(CallExpression)
    17U => Some(BooleanLiteral)
    18U => Some(NullLiteral)
    19U => Some(BigIntLiteral)
    20U => Some(RegExpLiteral)
    21U => Some(ThisExpression)
    22U => Some(SuperExpression)
    23U => Some(UnaryExpression)
    24U => Some(UpdateExpression)
    25U => Some(LogicalExpression)
    26U => Some(ConditionalExpression)
    27U => Some(SequenceExpression)
    28U => Some(MemberExpression)
    29U => Some(NewExpression)
    30U => Some(ChainExpression)
    31U => Some(ArrayExpression)
    32U => Some(ArrayHole)
    33U => Some(ObjectExpression)
    34U => Some(ObjectProperty)
    35U => Some(SpreadElement)
    36U => Some(TemplateLiteral)
    37U => Some(TemplateElement)
    38U => Some(TaggedTemplateExpression)
    39U => Some(ImportExpression)
    40U => Some(MetaProperty)
    41U => Some(PrivateIdentifier)
    42U => Some(IfStatement)
    43U => Some(WhileStatement)
    44U => Some(DoWhileStatement)
    45U => Some(ForStatement)
    46U => Some(ForInStatement)
    47U => Some(ForOfStatement)
    48U => Some(SwitchStatement)
    49U => Some(SwitchCase)
    50U => Some(TryStatement)
    51U => Some(CatchClause)
    52U => Some(WithStatement)
    53U => Some(ThrowStatement)
    54U => Some(BreakStatement)
    55U => Some(ContinueStatement)
    56U => Some(LabeledStatement)
    57U => Some(DebuggerStatement)
    58U => Some(ArrayPattern)
    59U => Some(ObjectPattern)
    60U => Some(RestElement)
    61U => Some(AssignmentPattern)
    62U => Some(PatternProperty)
    63U => Some(FunctionExpression)
    64U => Some(ArrowFunctionExpression)
    65U => Some(AwaitExpression)
    66U => Some(YieldExpression)
    67U => Some(ClassDeclaration)
    68U => Some(ClassExpression)
    69U => Some(ClassBody)
    70U => Some(PropertyDefinition)
    71U => Some(MethodDefinition)
    72U => Some(StaticBlock)
    73U => Some(ImportDeclaration)
    74U => Some(ImportDefaultSpecifier)
    75U => Some(ImportNamespaceSpecifier)
    76U => Some(ImportSpecifier)
    77U => Some(ImportAttribute)
    78U => Some(ExportNamedDeclaration)
    79U => Some(ExportDefaultDeclaration)
    80U => Some(ExportAllDeclaration)
    81U => Some(ExportSpecifier)
    _ => None
  }
}

///|
/// Allowed flags are centralized; reserved bits are rejected.
pub fn NodeKind::allowed_flags(self : NodeKind) -> UInt32 {
  match self {
    FunctionDeclaration | FunctionExpression => 15U
    ArrowFunctionExpression => 3U | ASYNC | ARROW_EXPRESSION_BODY
    NumericLiteral => 3U | LEGACY_OCTAL_NUMBER | LEGACY_NON_OCTAL_NUMBER
    StringLiteral =>
      3U | LEGACY_OCTAL_STRING_ESCAPE | LEGACY_NON_OCTAL_STRING_ESCAPE
    CallExpression => 3U | OPTIONAL_CALL
    NewExpression => 3U | NEW_WITH_ARGUMENTS
    ForOfStatement => 3U | FOR_AWAIT
    ExpressionStatement => 3U | DIRECTIVE | USE_STRICT_DIRECTIVE
    _ => 3U
  }
}

///|
/// Source-name role retained without allocating a separate identifier object.
#derive(Debug, Eq)
pub(all) enum IdentifierRole {
  Reference
  Binding
  Name
}

///|
/// Read the stable identifier role word.
pub fn IdentifierRole::id(self : IdentifierRole) -> UInt32 {
  match self {
    Reference => 0U
    Binding => 1U
    Name => 2U
  }
}

///|
/// Validate a role from an untrusted physical record.
pub fn IdentifierRole::from_id(id : UInt32) -> IdentifierRole? {
  match id {
    0U => Some(Reference)
    1U => Some(Binding)
    2U => Some(Name)
    _ => None
  }
}

///|
/// Semantic object-property form, with separate method and computed bits.
#derive(Debug, Eq)
pub(all) enum PropertyKind {
  Init
  Get
  Set
}

///|
/// Read the packed property form.
pub fn PropertyKind::id(self : PropertyKind) -> UInt32 {
  match self {
    Init => 0U
    Get => 1U
    Set => 2U
  }
}

///|
/// Reject the reserved property form.
pub fn PropertyKind::from_id(id : UInt32) -> PropertyKind? {
  match id {
    0U => Some(Init)
    1U => Some(Get)
    2U => Some(Set)
    _ => None
  }
}

///|
/// Source delimiter role of a template quasi.
#derive(Debug, Eq)
pub(all) enum TemplateRole {
  NoSubstitution
  Head
  Middle
  Tail
}

///|
/// Read the packed template delimiter role.
pub fn TemplateRole::id(self : TemplateRole) -> UInt32 {
  match self {
    NoSubstitution => 0U
    Head => 1U
    Middle => 2U
    Tail => 3U
  }
}

///|
/// Validate a template role word.
pub fn TemplateRole::from_id(id : UInt32) -> TemplateRole? {
  match id {
    0U => Some(NoSubstitution)
    1U => Some(Head)
    2U => Some(Middle)
    3U => Some(Tail)
    _ => None
  }
}

///|
/// Variable declaration form stored in a statement's third payload word.
#derive(Debug, Eq)
pub(all) enum VariableKind {
  Var
  Let
  Const
  Using
  AwaitUsing
}

///|
/// Read the stable declaration form ID.
pub fn VariableKind::id(self : VariableKind) -> UInt32 {
  match self {
    Var => 1U
    Let => 2U
    Const => 3U
    Using => 4U
    AwaitUsing => 5U
  }
}

///|
/// Return the canonical keyword.
pub fn VariableKind::spelling(self : VariableKind) -> String {
  match self {
    Var => "var"
    Let => "let"
    Const => "const"
    Using => "using"
    AwaitUsing => "await using"
  }
}

///|
/// Typed projections of the native node schema.
///
/// Raw text remains a source byte span; lists reference one shared extras
/// table. Function records reserve eight words, keeping common nodes at 16 B.
#valtype
#derive(Debug, Eq)
pub(all) enum NodeData {
  Program(IndexRange, Lang, SourceType)
  Identifier(@source.Span)
  NumericLiteral(@source.Span)
  StringLiteral(@source.Span)
  BinaryExpression(NodeId, NodeId, Operator)
  AssignmentExpression(NodeId, NodeId, Operator)
  ParenthesizedExpression(NodeId)
  VariableDeclarator(NodeId, NodeId?)
  VariableStatement(VariableKind, IndexRange)
  ExpressionStatement(NodeId)
  Block(IndexRange)
  FunctionDeclaration(NodeId?, IndexRange, IndexRange, NodeId?, NodeId)
  ReturnStatement(NodeId?)
  EmptyStatement
  ErrorNode
  CallExpression(NodeId, IndexRange, Bool)
  BooleanLiteral(Bool)
  NullLiteral
  BigIntLiteral(@source.Span)
  RegExpLiteral(@source.Span, UInt32)
  ThisExpression
  SuperExpression
  UnaryExpression(NodeId, Operator)
  UpdateExpression(NodeId, Operator, Bool)
  LogicalExpression(NodeId, NodeId, Operator)
  ConditionalExpression(NodeId, NodeId, NodeId)
  SequenceExpression(IndexRange)
  MemberExpression(NodeId, NodeId, Bool, Bool)
  NewExpression(NodeId, IndexRange, Bool)
  ChainExpression(NodeId)
  ArrayExpression(IndexRange)
  ArrayHole
  ObjectExpression(IndexRange)
  ObjectProperty(NodeId, NodeId, PropertyKind, Bool, Bool, Bool)
  SpreadElement(NodeId)
  TemplateLiteral(IndexRange, IndexRange)
  TemplateElement(@source.Span, TemplateRole, Bool)
  TaggedTemplateExpression(NodeId, NodeId)
  ImportExpression(NodeId, NodeId?)
  MetaProperty(NodeId, NodeId)
  PrivateIdentifier(@source.Span)
  IfStatement(NodeId, NodeId, NodeId?)
  WhileStatement(NodeId, NodeId)
  DoWhileStatement(NodeId, NodeId)
  ForStatement(NodeId?, NodeId?, NodeId?, NodeId)
  ForInStatement(NodeId, NodeId, NodeId)
  ForOfStatement(NodeId, NodeId, NodeId, Bool)
  SwitchStatement(NodeId, IndexRange)
  SwitchCase(NodeId?, IndexRange)
  TryStatement(NodeId, NodeId?, NodeId?)
  CatchClause(NodeId?, NodeId)
  WithStatement(NodeId, NodeId)
  ThrowStatement(NodeId)
  BreakStatement(NodeId?)
  ContinueStatement(NodeId?)
  LabeledStatement(NodeId, NodeId)
  DebuggerStatement
  ArrayPattern(IndexRange)
  ObjectPattern(IndexRange)
  RestElement(NodeId)
  AssignmentPattern(NodeId, NodeId)
  PatternProperty(NodeId, NodeId, Bool, Bool)
  FunctionExpression(NodeId?, IndexRange, IndexRange, NodeId?, NodeId)
  ArrowFunctionExpression(IndexRange, IndexRange, NodeId?, NodeId, Bool)
  AwaitExpression(NodeId)
  YieldExpression(NodeId?, Bool)
  ClassDeclaration(NodeId?, NodeId?, NodeId)
  ClassExpression(NodeId?, NodeId?, NodeId)
  ClassBody(IndexRange)
  PropertyDefinition(NodeId, NodeId?, Bool, Bool)
  MethodDefinition(NodeId, NodeId, MethodKind, Bool, Bool)
  StaticBlock(IndexRange)
  ImportDeclaration(IndexRange, NodeId, ImportAttributes)
  ImportDefaultSpecifier(NodeId)
  ImportNamespaceSpecifier(NodeId)
  ImportSpecifier(NodeId, NodeId)
  ImportAttribute(NodeId, NodeId)
  ExportNamedDeclaration(NodeSlot, IndexRange, NodeSlot, ImportAttributes)
  ExportDefaultDeclaration(NodeId)
  ExportAllDeclaration(NodeSlot, NodeId, ImportAttributes)
  ExportSpecifier(NodeId, NodeId)
}

///|
/// Checked storage, schema and lifecycle errors for builders and accessors.
#derive(Debug, Eq)
pub(all) suberror AstError {
  InvalidNode(NodeId)
  InvalidSpan(@source.Span)
  InvalidRange
  InvalidFlags(UInt32)
  InvalidPayload
  InvalidRoot
  FrozenBuilder
  OpenTransactions
  CommittedNode(NodeId)
  CapacityLimit
}

///|
/// Internal physical node; external APIs expose typed projections.
#valtype
priv struct HotNode {
  kind_flags : UInt32
  p0 : UInt32
  p1 : UInt32
  p2 : UInt32
}
