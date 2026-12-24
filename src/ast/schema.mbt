///|
/// Version of the compact native node/field schema.
pub const SCHEMA_VERSION : UInt32 = 34U

///|
/// Number of stable node kinds in the current native schema.
pub const NODE_KIND_COUNT : Int32 = 144

///|
/// The JSX opening tag uses a trailing slash instead of a closing tag.
pub const JSX_SELF_CLOSING : UInt32 = 4U

///|
/// The JSX name is namespace-qualified with a colon.
pub const JSX_NAMESPACE_NAME : UInt32 = 4U

///|
/// The JSX child expression includes a spread marker.
pub const JSX_SPREAD : UInt32 = 4U

///|
/// The enum declaration has a `const` prefix.
pub const CONST_ENUM : UInt32 = 4U

///|
/// The enum member's name is enclosed in brackets.
pub const COMPUTED_ENUM_MEMBER : UInt32 = 4U

///|
/// Explicit `type` modifier on a static module declaration or named specifier.
pub const TYPE_ONLY_MODULE : UInt32 = 4U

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
/// A Program was parsed using TypeScript declaration-file grammar.
pub const DECLARATION_FILE : UInt32 = 4U

///|
/// A TypeScript class contains an explicit `abstract` prefix.
pub const ABSTRACT_CLASS : UInt32 = 4U

///|
/// ArrowFunctionExpression has an expression body rather than a Block.
pub const ARROW_EXPRESSION_BODY : UInt32 = 8192U

///|
/// A type reference or invocation has an explicit angle list, possibly empty.
pub const TYPE_ARGUMENTS_PRESENT : UInt32 = 16384U

///|
/// An ImportType begins with `typeof`.
pub const TYPEOF_IMPORT_TYPE : UInt32 = 8192U

///|
/// A TypedParameter has an explicit question mark after its binding.
pub const PARAMETER_OPTIONAL : UInt32 = 16384U

///|
/// A TypedParameter has an explicit rest prefix.
pub const PARAMETER_REST : UInt32 = 32768U

///|
pub const THIS_PARAMETER : UInt32 = 8192U

///|
pub const TUPLE_OPTIONAL : UInt32 = 16384U

///|
pub const TUPLE_REST : UInt32 = 32768U

///|
pub const TYPE_MEMBER_OPTIONAL : UInt32 = 16384U

///|
pub const TYPE_MEMBER_READONLY : UInt32 = 32768U

///|
pub const TYPE_MEMBER_COMPUTED : UInt32 = 8192U

///|
pub const ABSTRACT_CONSTRUCTOR : UInt32 = 16384U

///|
pub const ASSERTS_PREDICATE : UInt32 = 16384U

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
  TypedVariableDeclarator
  KeywordType
  TypeReference
  QualifiedTypeName
  LiteralType
  ParenthesizedType
  ArrayType
  UnionType
  IntersectionType
  TypeOperator
  TypeParameter
  TypedParameter
  TupleType
  TupleElement
  TypeLiteral
  PropertySignature
  MethodSignature
  FunctionType
  ConstructorType
  CallSignature
  ConstructSignature
  IndexSignature
  GetSignature
  SetSignature
  TypeQuery
  TypePredicate
  AsExpression
  SatisfiesExpression
  TypeAssertionExpression
  NonNullExpression
  InstantiationExpression
  IndexedAccessType
  ConditionalType
  InferType
  MappedType
  TemplateLiteralType
  ImportType
  ImportTypeAttribute
  TypeAliasDeclaration
  InterfaceDeclaration
  FunctionSignature
  AmbientDeclaration
  TypedClassDeclaration
  TypedClassExpression
  TypedPropertyDefinition
  TypedMethodDefinition
  ParameterProperty
  EnumDeclaration
  EnumMember
  NamespaceDeclaration
  NamespaceBody
  ImportEqualsDeclaration
  ExternalModuleReference
  ExportEqualsDeclaration
  JsxElement
  JsxOpening
  JsxClosing
  JsxQualifiedName
  JsxAttribute
  JsxSpreadAttribute
  JsxExpression
  JsxText
  JsxString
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
    TypedVariableDeclarator => 82U
    KeywordType => 83U
    TypeReference => 84U
    QualifiedTypeName => 85U
    LiteralType => 86U
    ParenthesizedType => 87U
    ArrayType => 88U
    UnionType => 89U
    IntersectionType => 90U
    TypeOperator => 91U
    TypeParameter => 92U
    TypedParameter => 93U
    TupleType => 94U
    TupleElement => 95U
    TypeLiteral => 96U
    PropertySignature => 97U
    MethodSignature => 98U
    FunctionType => 99U
    ConstructorType => 100U
    CallSignature => 101U
    ConstructSignature => 102U
    IndexSignature => 103U
    GetSignature => 104U
    SetSignature => 105U
    TypeQuery => 106U
    TypePredicate => 107U
    AsExpression => 108U
    SatisfiesExpression => 109U
    TypeAssertionExpression => 110U
    NonNullExpression => 111U
    InstantiationExpression => 112U
    IndexedAccessType => 113U
    ConditionalType => 114U
    InferType => 115U
    MappedType => 116U
    TemplateLiteralType => 117U
    ImportType => 118U
    ImportTypeAttribute => 119U
    TypeAliasDeclaration => 120U
    InterfaceDeclaration => 121U
    FunctionSignature => 122U
    AmbientDeclaration => 123U
    TypedClassDeclaration => 124U
    TypedClassExpression => 125U
    TypedPropertyDefinition => 126U
    TypedMethodDefinition => 127U
    ParameterProperty => 128U
    EnumDeclaration => 129U
    EnumMember => 130U
    NamespaceDeclaration => 131U
    NamespaceBody => 132U
    ImportEqualsDeclaration => 133U
    ExternalModuleReference => 134U
    ExportEqualsDeclaration => 135U
    JsxElement => 136U
    JsxOpening => 137U
    JsxClosing => 138U
    JsxQualifiedName => 139U
    JsxAttribute => 140U
    JsxSpreadAttribute => 141U
    JsxExpression => 142U
    JsxText => 143U
    JsxString => 144U
  }
}

///|
/// Build the lookup once from the stable schema IDs, independent of enum tags.
let node_kinds_by_id : FixedArray[NodeKind?] = FixedArray::makei(
  NODE_KIND_COUNT + 1,
  index => node_kind_from_schema_id(index.reinterpret_as_uint()),
)

///|
fn node_kind_from_schema_id(id : UInt32) -> NodeKind? {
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
    82U => Some(TypedVariableDeclarator)
    83U => Some(KeywordType)
    84U => Some(TypeReference)
    85U => Some(QualifiedTypeName)
    86U => Some(LiteralType)
    87U => Some(ParenthesizedType)
    88U => Some(ArrayType)
    89U => Some(UnionType)
    90U => Some(IntersectionType)
    91U => Some(TypeOperator)
    92U => Some(TypeParameter)
    93U => Some(TypedParameter)
    94U => Some(TupleType)
    95U => Some(TupleElement)
    96U => Some(TypeLiteral)
    97U => Some(PropertySignature)
    98U => Some(MethodSignature)
    99U => Some(FunctionType)
    100U => Some(ConstructorType)
    101U => Some(CallSignature)
    102U => Some(ConstructSignature)
    103U => Some(IndexSignature)
    104U => Some(GetSignature)
    105U => Some(SetSignature)
    106U => Some(TypeQuery)
    107U => Some(TypePredicate)
    108U => Some(AsExpression)
    109U => Some(SatisfiesExpression)
    110U => Some(TypeAssertionExpression)
    111U => Some(NonNullExpression)
    112U => Some(InstantiationExpression)
    113U => Some(IndexedAccessType)
    114U => Some(ConditionalType)
    115U => Some(InferType)
    116U => Some(MappedType)
    117U => Some(TemplateLiteralType)
    118U => Some(ImportType)
    119U => Some(ImportTypeAttribute)
    120U => Some(TypeAliasDeclaration)
    121U => Some(InterfaceDeclaration)
    122U => Some(FunctionSignature)
    123U => Some(AmbientDeclaration)
    124U => Some(TypedClassDeclaration)
    125U => Some(TypedClassExpression)
    126U => Some(TypedPropertyDefinition)
    127U => Some(TypedMethodDefinition)
    128U => Some(ParameterProperty)
    129U => Some(EnumDeclaration)
    130U => Some(EnumMember)
    131U => Some(NamespaceDeclaration)
    132U => Some(NamespaceBody)
    133U => Some(ImportEqualsDeclaration)
    134U => Some(ExternalModuleReference)
    135U => Some(ExportEqualsDeclaration)
    136U => Some(JsxElement)
    137U => Some(JsxOpening)
    138U => Some(JsxClosing)
    139U => Some(JsxQualifiedName)
    140U => Some(JsxAttribute)
    141U => Some(JsxSpreadAttribute)
    142U => Some(JsxExpression)
    143U => Some(JsxText)
    144U => Some(JsxString)
    _ => None
  }
}

///|
/// Reject unknown kind IDs from caches or other untrusted inputs.
pub fn NodeKind::from_id(id : UInt32) -> NodeKind? {
  if id > NODE_KIND_COUNT.reinterpret_as_uint() {
    None
  } else {
    node_kinds_by_id[id.reinterpret_as_int()]
  }
}

///|
/// Allowed flags are centralized; reserved bits are rejected.
pub fn NodeKind::allowed_flags(self : NodeKind) -> UInt32 {
  match self {
    Program => 3U | DECLARATION_FILE
    TypedClassDeclaration | TypedClassExpression => 3U | ABSTRACT_CLASS
    TypedPropertyDefinition => 3U | CLASS_PROPERTY_FLAGS
    TypedMethodDefinition => 3U | CLASS_MODIFIERS | CLASS_OPTIONAL
    ParameterProperty =>
      3U | CLASS_ACCESSIBILITY | CLASS_READONLY | CLASS_OVERRIDE
    EnumDeclaration => 3U | CONST_ENUM
    EnumMember => 3U | COMPUTED_ENUM_MEMBER
    JsxOpening => 3U | JSX_SELF_CLOSING | TYPE_ARGUMENTS_PRESENT
    JsxQualifiedName => 3U | JSX_NAMESPACE_NAME
    JsxExpression => 3U | JSX_SPREAD
    ImportDeclaration
    | ImportEqualsDeclaration
    | ImportSpecifier
    | ExportNamedDeclaration
    | ExportAllDeclaration
    | ExportSpecifier => 3U | TYPE_ONLY_MODULE
    FunctionDeclaration | FunctionExpression | FunctionSignature => 15U
    ArrowFunctionExpression => 3U | ASYNC | ARROW_EXPRESSION_BODY
    TypeReference | TypeQuery | TaggedTemplateExpression =>
      3U | TYPE_ARGUMENTS_PRESENT
    TypedParameter => 3U | PARAMETER_OPTIONAL | PARAMETER_REST | THIS_PARAMETER
    TupleElement => 3U | TUPLE_OPTIONAL | TUPLE_REST
    PropertySignature | MethodSignature =>
      3U | TYPE_MEMBER_OPTIONAL | TYPE_MEMBER_READONLY | TYPE_MEMBER_COMPUTED
    GetSignature | SetSignature => 3U | TYPE_MEMBER_COMPUTED
    IndexSignature => 3U | TYPE_MEMBER_READONLY
    ImportType => 3U | TYPEOF_IMPORT_TYPE | TYPE_ARGUMENTS_PRESENT
    ConstructorType => 3U | ABSTRACT_CONSTRUCTOR
    TypePredicate => 3U | ASSERTS_PREDICATE
    NumericLiteral => 3U | LEGACY_OCTAL_NUMBER | LEGACY_NON_OCTAL_NUMBER
    StringLiteral =>
      3U | LEGACY_OCTAL_STRING_ESCAPE | LEGACY_NON_OCTAL_STRING_ESCAPE
    CallExpression => 3U | OPTIONAL_CALL | TYPE_ARGUMENTS_PRESENT
    NewExpression => 3U | NEW_WITH_ARGUMENTS | TYPE_ARGUMENTS_PRESENT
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
  TypedVariableDeclarator(NodeId, NodeId, NodeId?)
  KeywordType(TypeKeyword)
  TypeReference(NodeId, IndexRange)
  QualifiedTypeName(NodeId, NodeId)
  LiteralType(NodeId)
  ParenthesizedType(NodeId)
  ArrayType(NodeId)
  UnionType(IndexRange)
  IntersectionType(IndexRange)
  TypeOperator(NodeId, TypeOperator)
  TypeParameter(NodeId, NodeId?, NodeId?)
  TypedParameter(NodeId, NodeId?, NodeId?)
  TupleType(IndexRange)
  TupleElement(NodeId?, NodeId)
  TypeLiteral(IndexRange)
  PropertySignature(NodeId, NodeId?, NodeId?)
  TypeSignature(NodeKind, NodeId?, IndexRange, IndexRange, NodeId?)
  TypeQuery(NodeId, IndexRange)
  TypePredicate(NodeId, NodeId?)
  AsExpression(NodeId, NodeId)
  SatisfiesExpression(NodeId, NodeId)
  TypeAssertionExpression(NodeId, NodeId)
  NonNullExpression(NodeId)
  InstantiationExpression(NodeId, IndexRange)
  IndexedAccessType(NodeId, NodeId)
  ConditionalType(NodeId, NodeId, NodeId, NodeId)
  InferType(NodeId)
  MappedType(
    NodeId,
    NodeId?,
    NodeId?,
    IndexRange,
    MappedModifier,
    MappedModifier,
  )
  TemplateLiteralType(IndexRange, IndexRange)
  ImportType(NodeId, ImportAttributes, NodeId?, IndexRange)
  ImportTypeAttribute(NodeId, NodeId)
  TypeAliasDeclaration(NodeId, IndexRange, NodeId)
  InterfaceDeclaration(NodeId, IndexRange, IndexRange, NodeId)
  FunctionSignature(NodeId?, IndexRange, IndexRange, NodeId?)
  AmbientDeclaration(NodeId)
  TypedClassDeclaration(NodeId?, IndexRange, NodeId?, IndexRange, NodeId)
  TypedClassExpression(NodeId?, IndexRange, NodeId?, IndexRange, NodeId)
  TypedPropertyDefinition(NodeId, NodeId?, NodeId?, Bool, Bool)
  TypedMethodDefinition(NodeId, NodeId, MethodKind, Bool, Bool)
  ParameterProperty(NodeId)
  EnumDeclaration(NodeId, IndexRange)
  EnumMember(NodeId, NodeId?)
  NamespaceDeclaration(NamespaceForm, NodeId, NodeId?)
  NamespaceBody(IndexRange)
  ImportEqualsDeclaration(NodeId, NodeId)
  ExternalModuleReference(NodeId)
  ExportEqualsDeclaration(NodeId)
  JsxElement(NodeId, IndexRange, NodeId?)
  JsxOpening(NodeId?, IndexRange)
  JsxClosing(NodeId?)
  JsxQualifiedName(NodeId, NodeId)
  JsxAttribute(NodeId, NodeId?)
  JsxSpreadAttribute(NodeId)
  JsxExpression(NodeId?)
  JsxText
  JsxString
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
