///|
/// Generate deterministic, valid P0 JavaScript with unique top-level names.
///
/// Generation is performed before timing. Each group adds one function and one
/// const call, exactly 23 AST nodes; shared Program adds one more.
pub fn corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 65536 {
    return None
  }
  let buffer = @buffer.Buffer(capacity=groups * 96)
  buffer.write_bytesview(b"// moonbit-ts P0 native corpus v1\n")
  for group in 0..<groups {
    let number = group.to_string()
    buffer.write_bytesview(b"/* group */function f")
    buffer.write_string_utf8(number)
    buffer.write_bytesview(b"(a,b){const x=(a+1)*b;return x;}\nconst y")
    buffer.write_string_utf8(number)
    buffer.write_bytesview(b"=f")
    buffer.write_string_utf8(number)
    buffer.write_bytesview(b"(1,2);\n")
  }
  Some(buffer.to_bytes())
}

///|
/// Hash byte output without converting it to an intermediate String.
pub fn bytes_checksum(bytes : BytesView) -> UInt64 {
  for byte in bytes; hash = 0xcbf29ce484222325UL {
    continue (hash ^ byte.to_uint64()) * 0x100000001b3UL
  } nobreak {
    hash
  }
}

///|
/// Consume actual AST fields, child IDs, byte spans, text and optional tables.
///
/// This is an observer: it never triggers deferred parse or print work.
pub fn checksum(result : @ts.ParseResult) -> UInt64 {
  if result.has_errors() {
    abort("native corpus parse reported an error")
  }
  let tree = result.tree
  let mut hash = 0xcbf29ce484222325UL ^
    (if result.resource_management == Tc39V1 {
      0x5245534f55524345UL
    } else {
      0UL
    }) ^
    (
      (match result.source_phase {
        Disabled => 0UL
        Tc39V1 => 1UL
        YukuV1 => 2UL
      }) <<
      40
    ) ^
    (if result.deferred_imports == Tc39V1 { 1UL << 42 } else { 0UL }) ^
    (if result.import_assertions == Legacy2021 { 1UL << 43 } else { 0UL })
  for index in 0..<tree.node_count() {
    let id = @ts.NodeId::from_index(index).unwrap()
    let kind = try! tree.kind(id)
    let span = try! tree.span(id)
    hash = (hash ^ kind.id().to_uint64()) * 0x100000001b3UL
    hash = (hash ^ span.start.to_uint64()) * 0x100000001b3UL
    hash = (hash ^ span.end.to_uint64()) * 0x100000001b3UL
    hash = (hash ^ (try! tree.flags(id)).to_uint64()) * 0x100000001b3UL
    if kind is (ImportDeclaration | ImportExpression) {
      hash = (hash ^ (try! tree.import_phase(id)).id().to_uint64()) *
        0x100000001b3UL
    }
    for child in 0..<(try! tree.child_count(id)) {
      hash = (hash ^ (try! tree.child_at(id, child)).raw().to_uint64()) *
        0x100000001b3UL
    }
    match (try! tree.data(id)) {
      KeywordType(keyword) =>
        hash = (hash ^ keyword.id().to_uint64()) * 0x100000001b3UL
      ExportNamedDeclaration(declaration, specifiers, source, attributes) => {
        hash = (hash ^ export_slot(declaration)) * 0x100000001b3UL
        hash = (hash ^ specifiers.start().to_uint64()) * 0x100000001b3UL
        hash = (hash ^ specifiers.length().to_uint64()) * 0x100000001b3UL
        hash = (hash ^ export_slot(source)) * 0x100000001b3UL
        hash = export_attribute_hash(hash, attributes)
      }
      ExportAllDeclaration(exported, source, attributes) => {
        hash = (hash ^ export_slot(exported)) * 0x100000001b3UL
        hash = (hash ^ source.raw().to_uint64()) * 0x100000001b3UL
        hash = export_attribute_hash(hash, attributes)
      }
      ExportDefaultDeclaration(child) =>
        hash = (hash ^ child.raw().to_uint64()) * 0x100000001b3UL
      ExportSpecifier(origin, exported) => {
        hash = (hash ^ origin.raw().to_uint64()) * 0x100000001b3UL
        hash = (hash ^ exported.raw().to_uint64()) * 0x100000001b3UL
      }
      ImportDeclaration(specifiers, source, attributes) => {
        hash = (hash ^ specifiers.start().to_uint64()) * 0x100000001b3UL
        hash = (hash ^ specifiers.length().to_uint64()) * 0x100000001b3UL
        hash = (hash ^ source.raw().to_uint64()) * 0x100000001b3UL
        hash = export_attribute_hash(hash, attributes)
      }
      Program(body, lang, source_type) => {
        if lang != result.lang || source_type != result.source_type {
          abort("native corpus root language/goal differs from ParseResult")
        }
        let language = match lang {
          JavaScript => 0UL
          Jsx => 1UL
          TypeScript => 2UL
          Tsx => 3UL
        }
        let goal = match source_type {
          Module => 0UL
          Script => 1UL
          CommonJs => 2UL
        }
        hash = (hash ^ body.start().to_uint64()) * 0x100000001b3UL
        hash = (hash ^ body.length().to_uint64()) * 0x100000001b3UL
        hash = (hash ^ language) * 0x100000001b3UL
        hash = (hash ^ goal) * 0x100000001b3UL
      }
      Identifier(_) => {
        hash = (hash ^ (try! tree.identifier_role(id)).id().to_uint64()) *
          0x100000001b3UL
        hash = hash ^ bytes_checksum(try! tree.raw_text(id))
      }
      PrivateIdentifier(_)
      | NumericLiteral(_)
      | StringLiteral(_)
      | BigIntLiteral(_) => hash = hash ^ bytes_checksum(try! tree.raw_text(id))
      BooleanLiteral(value) => hash = hash ^ (if value { 1UL } else { 0UL })
      RegExpLiteral(pattern, mask) => {
        hash = hash ^ bytes_checksum(try! tree.raw_text(id))
        hash = (hash ^ pattern.start.to_uint64()) * 0x100000001b3UL
        hash = (hash ^ pattern.end.to_uint64()) * 0x100000001b3UL
        hash = (hash ^ mask.to_uint64()) * 0x100000001b3UL
      }
      BinaryExpression(_, _, operator)
      | LogicalExpression(_, _, operator)
      | UnaryExpression(_, operator)
      | AssignmentExpression(_, _, operator) =>
        hash = hash ^ operator.id().to_uint64()
      UpdateExpression(_, operator, prefix) =>
        hash = hash ^
          (operator.id().to_uint64() * 2UL + (if prefix { 1UL } else { 0UL }))
      VariableStatement(kind, _) => hash = hash ^ kind.id().to_uint64()
      FunctionDeclaration(name, types, parameters, return_type, _)
      | FunctionExpression(name, types, parameters, return_type, _) => {
        let slots = (if name is Some(_) { 1UL } else { 0UL }) |
          (if return_type is Some(_) { 2UL } else { 0UL })
        hash = (hash ^ slots) * 0x100000001b3UL
        hash = (hash ^ types.length().to_uint64()) * 0x100000001b3UL
        hash = (hash ^ parameters.length().to_uint64()) * 0x100000001b3UL
      }
      ArrowFunctionExpression(types, parameters, return_type, _, expression) => {
        hash = (hash ^ (if return_type is Some(_) { 1UL } else { 0UL })) *
          0x100000001b3UL
        hash = (hash ^ types.length().to_uint64()) * 0x100000001b3UL
        hash = (hash ^ parameters.length().to_uint64()) * 0x100000001b3UL
        hash = (hash ^ (if expression { 1UL } else { 0UL })) * 0x100000001b3UL
      }
      YieldExpression(argument, delegate) => {
        let bits = (if argument is Some(_) { 1UL } else { 0UL }) |
          (if delegate { 2UL } else { 0UL })
        hash = (hash ^ bits) * 0x100000001b3UL
      }
      ClassDeclaration(name, heritage, _)
      | ClassExpression(name, heritage, _) => {
        let slots = (if name is Some(_) { 1UL } else { 0UL }) |
          (if heritage is Some(_) { 2UL } else { 0UL })
        hash = (hash ^ slots) * 0x100000001b3UL
      }
      MethodDefinition(_, _, kind, computed, is_static) => {
        let bits = kind.id().to_uint64() |
          (if computed { 4UL } else { 0UL }) |
          (if is_static { 8UL } else { 0UL })
        hash = (hash ^ bits) * 0x100000001b3UL
      }
      PropertyDefinition(_, value, computed, is_static) => {
        let bits = (if value is Some(_) { 1UL } else { 0UL }) |
          (if computed { 2UL } else { 0UL }) |
          (if is_static { 4UL } else { 0UL })
        hash = (hash ^ bits) * 0x100000001b3UL
      }
      ObjectProperty(_, _, form, is_method, shorthand, computed) => {
        let bits = form.id().to_uint64() |
          (if is_method { 4UL } else { 0UL }) |
          (if shorthand { 8UL } else { 0UL }) |
          (if computed { 16UL } else { 0UL })
        hash = (hash ^ bits) * 0x100000001b3UL
      }
      PatternProperty(_, _, shorthand, computed) => {
        let bits = (if shorthand { 1UL } else { 0UL }) |
          (if computed { 2UL } else { 0UL })
        hash = (hash ^ bits) * 0x100000001b3UL
      }
      ForStatement(initializer, condition, update, _) => {
        let slots = (if initializer is Some(_) { 1UL } else { 0UL }) |
          (if condition is Some(_) { 2UL } else { 0UL }) |
          (if update is Some(_) { 4UL } else { 0UL })
        hash = (hash ^ slots) * 0x100000001b3UL
      }
      SwitchCase(condition, _) =>
        hash = (hash ^ (if condition is Some(_) { 1UL } else { 0UL })) *
          0x100000001b3UL
      TryStatement(_, handler, finalizer) => {
        let slots = (if handler is Some(_) { 1UL } else { 0UL }) |
          (if finalizer is Some(_) { 2UL } else { 0UL })
        hash = (hash ^ slots) * 0x100000001b3UL
      }
      CatchClause(parameter, _) =>
        hash = (hash ^ (if parameter is Some(_) { 1UL } else { 0UL })) *
          0x100000001b3UL
      BreakStatement(label) | ContinueStatement(label) =>
        hash = (hash ^ (if label is Some(_) { 1UL } else { 0UL })) *
          0x100000001b3UL
      TemplateElement(raw, role, invalid_escape) => {
        hash = hash ^ bytes_checksum(tree.source().slice(raw).unwrap())
        hash = hash ^ role.id().to_uint64()
        hash = hash ^ (if invalid_escape { 0x100UL } else { 0UL })
      }
      MemberExpression(_, _, computed, optional) =>
        hash = hash ^
          (
            (if computed { 1UL } else { 0UL }) +
            (if optional { 2UL } else { 0UL })
          )
      _ => ()
    }
  }
  hash = hash ^ result.comments().length().to_uint64()
  for comment in result.comments() {
    hash = (hash ^ comment.span.start.to_uint64()) * 0x100000001b3UL
    hash = (hash ^ comment.span.end.to_uint64()) * 0x100000001b3UL
  }
  hash = hash ^ result.tokens().length().to_uint64()
  for token in result.tokens() {
    hash = (hash ^ token.kind.id().to_uint64()) * 0x100000001b3UL
    hash = (hash ^ token.flags.to_uint64()) * 0x100000001b3UL
    hash = (hash ^ token.span.start.to_uint64()) * 0x100000001b3UL
    hash = (hash ^ token.span.end.to_uint64()) * 0x100000001b3UL
  }
  hash
}

///|
/// Preserve absent versus a present child zero in the full AST observer.
fn export_slot(slot : @ts.NodeSlot) -> UInt64 {
  match slot {
    Absent => 0UL
    Present(id) => id.raw().to_uint64() + 1UL
  }
}

///|
/// Consume both explicit attribute presence and the shared range's physical fields.
fn export_attribute_hash(
  hash : UInt64,
  attributes : @ts.ImportAttributes,
) -> UInt64 {
  match attributes {
    Absent => (hash ^ 0UL) * 0x100000001b3UL
    Present(entries) | LegacyAssert(entries) => {
      let hash = (hash ^ attributes.id().to_uint64()) * 0x100000001b3UL
      let hash = (hash ^ entries.start().to_uint64()) * 0x100000001b3UL
      (hash ^ entries.length().to_uint64()) * 0x100000001b3UL
    }
  }
}
