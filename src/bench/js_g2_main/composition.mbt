///|
priv struct CaseWitness {
  kind : @ts.NodeKind
  span : @ts.Span
}

///|
let expression_payloads : ReadOnlyArray[(String, String, @ts.NodeKind)] = [
  ("arrow", "(x) => x + 1", ArrowFunctionExpression),
  (
    "async-arrow-regexp-default",
    "async({x=/x/u}) => await x",
    ArrowFunctionExpression,
  ),
  (
    "async-generator-for-await",
    "async function* (...xs){for await(const x of xs)yield x;}",
    FunctionExpression,
  ),
  (
    "ordinary-function-new-target",
    "function(){return () => new.target;}",
    FunctionExpression,
  ),
  (
    "class-private-and-home-object",
    "class extends Base{#p;get size(){return super.size??this.#p;}}",
    ClassExpression,
  ),
  (
    "class-static-and-nested-arrow",
    "class extends Base{static{const f=()=>super.x;}}",
    ClassExpression,
  ),
  (
    "object-method-home-object",
    "{get x(){return super.x;}, async *run(){yield await x;}}",
    ObjectExpression,
  ),
  ("regexp-unicode-sets", "/[[a-z]--[aeiou]]/v", RegExpLiteral),
  (
    "nested-tagged-templates",
    "tag`π${inner`${/r/.source}`}`",
    TaggedTemplateExpression,
  ),
  ("optional-chain", "receiver?.items?.[0]?.(/r/)", ChainExpression),
  ("nullish-assignment", "receiver.slot ??= /r/", AssignmentExpression),
  ("dynamic-import", "import('m',{with:{type:'json'}})", ImportExpression),
]

///|
let expression_carriers : ReadOnlyArray[(String, String, String)] = [
  ("array-element", "let carrier=[", "];"),
  ("computed-key", "let carrier={ [", "]: 0 };"),
  ("binding-default", "const {key: value=", "} = carrier;"),
  ("class-initializer", "class Holder { value=", ";}"),
  ("object-method-return", "let carrier={ m(){ return ", ";} };"),
  ("template-substitution", "let carrier=tag`prefix ${", "} tail`;"),
  ("import-options", "let carrier=import('m',", ");"),
  ("optional-argument", "let carrier=caller?.(", ");"),
]

///|
fn check_witness(result : @ts.ParseResult, witness : CaseWitness) -> Unit raise {
  let tree = result.tree
  let body = tree.root()
  assert_eq(tree.child_count(body), 2)
  let tail = tree.child_at(body, 1)
  assert_eq(tree.kind(tail), DebuggerStatement)
  assert_eq(result.source().slice(tree.span(tail)), Some(b"debugger;"[:]))
  let mut count = 0
  for index in 0..<tree.node_count() {
    let node = @ts.NodeId::from_index(index).unwrap()
    if tree.kind(node) == witness.kind && tree.span(node) == witness.span {
      count += 1
    }
  }
  assert_eq(
    count,
    1,
    msg="missing precise nested AST kind/span: \{Repr(witness.kind)} \{Repr(witness.span)}",
  )
}

///|
fn composition_matrix() -> Json {
  let records : Array[Json] = []
  for (carrier, before, after) in expression_carriers {
    for (payload, expression, kind) in expression_payloads {
      let source = before + expression + after + "debugger;"
      let start = @utf8.encode(before).length()
      let end = start + @utf8.encode(expression).length()
      let witness : CaseWitness = { kind, span: { start, end, }, }
      for goal in ["Script", "Module", "CommonJs"] {
        records.push(
          report_case(
            carrier + "/" + payload,
            source,
            goal,
            true,
            records.length(),
            witness~,
          ),
        )
      }
    }
  }
  {
    "backend": "native",
    "corpus": "expression-composition",
    "records": records,
  }
}
