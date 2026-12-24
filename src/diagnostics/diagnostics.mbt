///|
/// Version of the structured native diagnostics schema.
pub const SCHEMA_VERSION : UInt32 = 29U

///|
/// Diagnostic categories with stable IDs, separate from upstream TS codes.
#derive(Debug, Eq)
pub(all) enum Code {
  UnexpectedToken
  ExpectedToken
  ExpectedExpression
  UnterminatedComment
  UnterminatedString
  InvalidUtf8
  UnsupportedSyntax
  UnsupportedLanguage
  NodeBudgetExceeded
  WorkBudgetExceeded
  ScratchBudgetExceeded
  OutputBudgetExceeded
  InvalidAst
  InvalidIdentifier
  InvalidIdentifierEscape
  InvalidNumber
  InvalidStringEscape
  UnterminatedRegExp
  InvalidRegExpFlags
  UnterminatedTemplate
  InvalidJsxText
  InvalidAssignmentTarget
  InvalidExponentiation
  InvalidNullishMix
  InvalidDelete
  InvalidEscapedOperator
  InvalidOptionalChain
  InvalidNewCallee
  InvalidImportCall
  InvalidMetaProperty
  InvalidPrivateName
  InvalidObjectProperty
  DuplicateProto
  InvalidTemplateEscape
  InvalidBindingIdentifier
  MissingInitializer
  InvalidForHead
  InvalidJumpTarget
  DuplicateLabel
  LineTerminatorAfterThrow
  DuplicateDefault
  StrictWith
  InvalidTry
  DuplicateParameter
  InvalidParameter
  StrictNonSimpleParameters
  LineTerminatorBeforeArrow
  AwaitInParameters
  YieldInParameters
  InvalidAccessorParameters
  InvalidSuperExpression
  InvalidSuperProperty
  InvalidSuperCall
  DuplicateBinding
  InvalidResourceScope
  InvalidClassField
  InvalidFieldArguments
  InvalidClassMethod
  InvalidConstructor
  DuplicateConstructor
  DuplicatePrivateName
  InvalidStaticArguments
  InvalidStaticAwait
  InvalidStaticReturn
  InvalidModuleContext
  InvalidModuleSpecifier
  InvalidImportSpecifier
  InvalidImportAttribute
  DuplicateImportAttribute
  InvalidModuleExportName
  InvalidExportDeclaration
  InvalidExportReference
  InvalidExportAttributes
  UnsupportedModuleExtension
  InvalidSourceImportSpecifier
  InvalidDeferredImportSpecifier
  InvalidRegExpPattern
}

///|
/// Read the stable diagnostic identity without formatting its message.
pub fn Code::id(self : Code) -> UInt32 {
  match self {
    UnexpectedToken => 1001U
    ExpectedToken => 1002U
    ExpectedExpression => 1003U
    UnterminatedComment => 1004U
    UnterminatedString => 1005U
    InvalidUtf8 => 1006U
    UnsupportedSyntax => 1007U
    UnsupportedLanguage => 1008U
    NodeBudgetExceeded => 2001U
    WorkBudgetExceeded => 2002U
    ScratchBudgetExceeded => 2003U
    OutputBudgetExceeded => 2004U
    InvalidAst => 3001U
    InvalidIdentifier => 1009U
    InvalidIdentifierEscape => 1010U
    InvalidNumber => 1011U
    InvalidStringEscape => 1012U
    UnterminatedRegExp => 1013U
    InvalidRegExpFlags => 1014U
    UnterminatedTemplate => 1015U
    InvalidJsxText => 1016U
    InvalidAssignmentTarget => 1017U
    InvalidExponentiation => 1018U
    InvalidNullishMix => 1019U
    InvalidDelete => 1020U
    InvalidEscapedOperator => 1021U
    InvalidOptionalChain => 1022U
    InvalidNewCallee => 1023U
    InvalidImportCall => 1024U
    InvalidMetaProperty => 1025U
    InvalidPrivateName => 1026U
    InvalidObjectProperty => 1027U
    DuplicateProto => 1028U
    InvalidTemplateEscape => 1029U
    InvalidBindingIdentifier => 1030U
    MissingInitializer => 1031U
    InvalidForHead => 1032U
    InvalidJumpTarget => 1033U
    DuplicateLabel => 1034U
    LineTerminatorAfterThrow => 1035U
    DuplicateDefault => 1036U
    StrictWith => 1037U
    InvalidTry => 1038U
    DuplicateParameter => 1039U
    InvalidParameter => 1040U
    StrictNonSimpleParameters => 1041U
    LineTerminatorBeforeArrow => 1042U
    AwaitInParameters => 1043U
    YieldInParameters => 1044U
    InvalidAccessorParameters => 1045U
    InvalidSuperExpression => 1046U
    InvalidSuperProperty => 1047U
    InvalidSuperCall => 1048U
    DuplicateBinding => 1049U
    InvalidResourceScope => 1050U
    InvalidClassField => 1051U
    InvalidFieldArguments => 1052U
    InvalidClassMethod => 1053U
    InvalidConstructor => 1054U
    DuplicateConstructor => 1055U
    DuplicatePrivateName => 1056U
    InvalidStaticArguments => 1057U
    InvalidStaticAwait => 1058U
    InvalidStaticReturn => 1059U
    InvalidModuleContext => 1060U
    InvalidModuleSpecifier => 1061U
    InvalidImportSpecifier => 1062U
    InvalidImportAttribute => 1063U
    DuplicateImportAttribute => 1064U
    InvalidModuleExportName => 1065U
    InvalidExportDeclaration => 1066U
    InvalidExportReference => 1067U
    InvalidExportAttributes => 1068U
    UnsupportedModuleExtension => 1069U
    InvalidSourceImportSpecifier => 1070U
    InvalidDeferredImportSpecifier => 1071U
    InvalidRegExpPattern => 1072U
  }
}

///|
/// The ordered severity of a diagnostic.
#derive(Debug, Eq, ToJson)
pub(all) enum Severity {
  Error
  Warning
}

///|
/// Parameters retained structurally until a message is requested.
#derive(Debug, Eq, ToJson)
pub(all) enum Parameter {
  Text(String)
  Number(Int32)
}

///|
/// Immutable diagnostic value with byte offsets and retained parameters.
///
/// parameters() returns a read-only view; construction copies the parameter
/// sequence to prevent a caller's mutable scratch array changing this value.
#derive(Debug)
pub struct Diagnostic {
  code : Code
  severity : Severity
  span : @source.Span
  priv parameters : Array[Parameter]
}

///|
/// Share empty parameter storage across diagnostics without arguments.
let empty_parameters : Array[Parameter] = []

///|
/// Create a structural diagnostic; source ownership belongs to the parse result.
pub fn Diagnostic::Diagnostic(
  code : Code,
  span : @source.Span,
  severity~ : Severity = Error,
  parameters~ : ArrayView[Parameter] = [],
) -> Diagnostic {
  let parameters = if parameters.is_empty() {
    empty_parameters
  } else {
    parameters.to_owned()
  }
  { code, span, severity, parameters, }
}

///|
/// Read diagnostic parameters without exposing mutable storage.
pub fn Diagnostic::parameters(self : Diagnostic) -> ArrayView[Parameter] {
  self.parameters[:]
}

///|
/// Format the initial message only when the caller asks for it.
pub fn Diagnostic::message(self : Diagnostic) -> String {
  match self.code {
    InvalidRegExpPattern =>
      match self.parameters.get(0) {
        Some(Number(reason)) =>
          match reason {
            1 => "Invalid UTF-8 in a regular expression pattern."
            2 => "Unexpected character in a regular expression pattern."
            3 => "Invalid regular expression group."
            4 => "Unterminated regular expression group."
            5 => "Unterminated regular expression character class."
            6 => "Unterminated regular expression escape."
            7 => "Invalid regular expression escape."
            8 => "Invalid regular expression backreference."
            9 => "Invalid regular expression quantifier."
            10 => "A regular expression quantifier minimum exceeds its maximum."
            11 => "A regular expression quantifier has no repeatable term."
            12 => "Invalid regular expression character range."
            13 => "Regular expression validation exceeded its work budget."
            14 => "Regular expression validation exceeded its depth budget."
            15 => "Regular expression validation exceeded its capture budget."
            16 => "Invalid regular expression capture name."
            17 => "A named regular expression backreference has no capture."
            18 =>
              "Regular expression captures with this name can participate together."
            19 => "Invalid regular expression modifier flags."
            20 => "Invalid Unicode property in a regular expression."
            21 => "Invalid Unicode set in a regular expression."
            22 => "Invalid Unicode class string in a regular expression."
            23 => "A negated Unicode set cannot contain strings."
            _ => "Invalid regular expression pattern."
          }
        _ => "Invalid regular expression pattern."
      }
    InvalidModuleContext =>
      "Static module declarations require the top-level Module statement list."
    InvalidModuleSpecifier =>
      "A static module specifier must be a string literal."
    InvalidImportSpecifier => "Invalid static import clause or specifier."
    InvalidImportAttribute =>
      "Import attributes require identifier-name or string keys and string values."
    DuplicateImportAttribute =>
      "Import attribute keys cannot have duplicate canonical values."
    InvalidModuleExportName =>
      "A string module export name must contain well-formed Unicode."
    InvalidExportDeclaration =>
      "An export requires var, let, const, function, class, a default value or a module clause."
    InvalidExportReference =>
      "A local export without a from clause must name an identifier reference."
    InvalidExportAttributes =>
      "Export attributes require a from clause and a string module source."
    UnsupportedModuleExtension =>
      "This module extension requires an explicit supported version."
    InvalidSourceImportSpecifier =>
      "A source import requires exactly one binding and attributes permitted by its version."
    InvalidDeferredImportSpecifier =>
      "A deferred import requires exactly one namespace binding."
    DuplicatePrivateName =>
      "A private name can be declared only once, except for a getter/setter pair with matching staticness."
    InvalidStaticArguments =>
      "Arguments references are forbidden in class static blocks."
    InvalidStaticAwait => "Await is forbidden in a class static block body."
    InvalidStaticReturn => "Return is forbidden in a class static block body."
    InvalidClassMethod => "Invalid class method name."
    InvalidConstructor =>
      "A constructor cannot be async, a generator or an accessor."
    DuplicateConstructor => "A class cannot declare more than one constructor."
    UnexpectedToken => "Unexpected token."
    ExpectedToken =>
      match self.parameters.get(0) {
        Some(Text(value)) => "Expected \{value}."
        _ => "Expected a token."
      }
    ExpectedExpression => "Expected an expression."
    UnterminatedComment => "Unterminated block comment."
    UnterminatedString => "Unterminated string literal."
    InvalidUtf8 => "Invalid UTF-8 source bytes."
    UnsupportedSyntax =>
      match self.parameters.get(0) {
        Some(Text(feature)) => "Syntax extension \{feature} is not implemented."
        _ => "Syntax is not supported by this prototype."
      }
    UnsupportedLanguage => "Language is not supported by this prototype."
    NodeBudgetExceeded => "AST node or payload budget exceeded."
    WorkBudgetExceeded => "Parser work or nesting budget exceeded."
    ScratchBudgetExceeded => "Parser temporary storage budget exceeded."
    OutputBudgetExceeded => "Type erasure output byte budget exceeded."
    InvalidAst => "Invalid AST schema or node reference."
    InvalidIdentifier => "Invalid identifier spelling."
    InvalidIdentifierEscape => "Invalid Unicode escape in identifier."
    InvalidNumber =>
      "Invalid numeric literal spelling or strict-mode legacy form."
    InvalidStringEscape =>
      "Invalid escape sequence or strict-mode legacy escape."
    UnterminatedRegExp => "Unterminated regular expression literal."
    UnterminatedTemplate => "Unterminated template literal."
    InvalidJsxText => "Unescaped closing delimiter in JSX text."
    InvalidRegExpFlags =>
      "Invalid, duplicate, or incompatible regular expression flags."
    InvalidAssignmentTarget => "Invalid assignment or update target."
    InvalidExponentiation =>
      "A unary expression must be parenthesized on the left of exponentiation."
    InvalidNullishMix =>
      "Nullish coalescing cannot mix with logical operators without parentheses."
    InvalidDelete =>
      "A private member or a strict unqualified identifier cannot be deleted."
    InvalidEscapedOperator =>
      "A keyword operator cannot contain a Unicode escape."
    InvalidOptionalChain => "Invalid optional-chain link."
    InvalidNewCallee => "Invalid unparenthesized constructor expression."
    InvalidImportCall =>
      "Dynamic import requires one or two non-spread arguments."
    InvalidMetaProperty => "Invalid meta property or enclosing context."
    InvalidPrivateName =>
      "A private name requires a member or brand-check role."
    InvalidObjectProperty =>
      "Invalid object property or missing property value."
    DuplicateProto =>
      "An object literal cannot contain duplicate __proto__ setters."
    InvalidTemplateEscape =>
      "An untagged template cannot contain an invalid escape."
    InvalidBindingIdentifier =>
      "Invalid binding identifier or restricted declaration name."
    MissingInitializer => "This declaration requires an initializer."
    InvalidForHead => "Invalid for statement header or declaration."
    InvalidJumpTarget => "Invalid break or continue target in this context."
    DuplicateLabel =>
      "A label cannot duplicate an active label in this function."
    LineTerminatorAfterThrow => "A line terminator cannot follow throw."
    DuplicateDefault => "A switch cannot contain more than one default clause."
    StrictWith => "A with statement is forbidden in strict code."
    InvalidTry =>
      "A try statement requires catch or finally in the prescribed order."
    DuplicateParameter =>
      "Arrow, strict or non-simple function parameters cannot contain duplicate names."
    InvalidParameter => "Invalid function parameter or rest placement."
    StrictNonSimpleParameters =>
      "A function with non-simple parameters cannot contain a use-strict directive."
    LineTerminatorBeforeArrow => "A line terminator is forbidden before =>."
    AwaitInParameters =>
      "An await expression is forbidden in formal parameters."
    YieldInParameters => "A yield expression is forbidden in formal parameters."
    InvalidAccessorParameters => "Invalid getter or setter parameter list."
    InvalidSuperExpression =>
      "Super must be followed by a member access or argument list."
    InvalidSuperProperty =>
      "Super property access requires a method's lexical HomeObject."
    InvalidSuperCall =>
      "Super calls require a derived constructor's lexical permission."
    DuplicateBinding =>
      "A lexical declaration, catch binding, or import clause cannot contain duplicate names."
    InvalidResourceScope =>
      "Resource declarations require an explicit scope in a Script."
    InvalidClassField => "Invalid class field name or syntax."
    InvalidFieldArguments =>
      "Arguments references are forbidden in class field initializers."
  }
}

///|
/// Export a stable structural representation without eagerly formatting text.
pub impl ToJson for Diagnostic with fn to_json(self) {
  {
    "code": self.code.id(),
    "severity": if self.severity == Error {
      "error"
    } else {
      "warning"
    },
    "span": self.span,
    "parameters": self.parameters,
  }
}
