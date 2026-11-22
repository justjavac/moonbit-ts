///|
/// Extend the fixed structural oracle with explicit holes and property roles.
fn collection_shape(tree : @ast.Tree, id : @ast.NodeId) -> String raise {
  match tree.data(id) {
    ArrayExpression(values) | ObjectExpression(values) => {
      let output = StringBuilder()
      output.write_string(
        if tree.kind(id) == ArrayExpression {
          "array("
        } else {
          "object("
        },
      )
      for i in 0..<values.length() {
        if i > 0 {
          output.write_string(",")
        }
        output.write_string(collection_shape(tree, tree.list_at(values, i)))
      }
      output.write_string(")")
      output.to_string()
    }
    ArrayHole => "hole"
    ObjectProperty(key, value, Init, false, shorthand, computed) => {
      let tag = if computed {
        "comp"
      } else if shorthand {
        "short"
      } else {
        "prop"
      }
      "\{tag}(\{collection_shape(tree, key)},\{collection_shape(tree, value)})"
    }
    SpreadElement(value) => "spread(\{collection_shape(tree, value)})"
    ParenthesizedExpression(inner) => collection_shape(tree, inner)
    MemberExpression(object_node, property, computed, optional) => {
      let tag = if computed { "get" } else { "dot" }
      "\{tag}\{if optional { "?" } else { "" }}(\{collection_shape(tree, object_node)},\{collection_shape(tree, property)})"
    }
    CallExpression(callee, args, optional)
    | NewExpression(callee, args, optional) => {
      let tag = if tree.kind(id) == CallExpression {
        if optional {
          "call?"
        } else {
          "call"
        }
      } else if optional {
        "new1"
      } else {
        "new0"
      }
      let output = StringBuilder()
      output.write_string("\{tag}(\{collection_shape(tree, callee)}")
      for i in 0..<args.length() {
        output.write_string(",\{collection_shape(tree, tree.list_at(args, i))}")
      }
      output.write_string(")")
      output.to_string()
    }
    ChainExpression(inner) => "chain(\{collection_shape(tree, inner)})"
    BooleanLiteral(value) => if value { "true" } else { "false" }
    NullLiteral => "null"
    ImportExpression(source, options) =>
      "import(\{collection_shape(tree, source)}\{match options { Some(id) => ",\{collection_shape(tree, id)}"; None => "" }})"
    _ => lhs_shape(tree, id)
  }
}

///|
test "array fixed oracle distinguishes empty trailing comma elisions and spread" {
  let cases : Array[(Bytes, String)] = [
    (b"[];", "array()"),
    (b"[,];", "array(hole)"),
    (b"[,,];", "array(hole,hole)"),
    (b"[a,];", "array(a)"),
    (b"[a,,];", "array(a,hole)"),
    (b"[...a,];", "array(spread(a))"),
    (b"[...a,,b,];", "array(spread(a),hole,b)"),
    (b"[[a],[],[,]];", "array(array(a),array(),array(hole))"),
    (b"[f(a),obj?.[x],new C()];", "array(call(f,a),chain(get?(obj,x)),new1(C))"),
  ]
  for (bytes, expected) in cases {
    for preserve_parens in [false, true] {
      let result = @parser.parse(
        input(bytes),
        lang=JavaScript,
        preserve_parens~,
      )
      assert_false(result.has_errors())
      assert_eq(collection_shape(result.tree, primary(result)), expected)
      result.tree.validate()
    }
  }
  let result = @parser.parse(input(b"[,,];"), lang=JavaScript)
  let tree = result.tree
  let array = primary(result)
  for i in 0..<2 {
    let hole = tree.child_at(array, i)
    assert_eq(tree.kind(hole), ArrayHole)
    assert_eq(tree.span(hole), { start: i + 1, end: i + 1, })
    assert_eq(tree.flags(hole), @ast.SYNTHETIC)
    assert_eq(tree.child_count(hole), 0)
  }
}

///|
test "object fixed oracle retains keys shorthand computed spread and nesting" {
  let cases : Array[(Bytes, String)] = [
    (b"({});", "object()"),
    (b"({a:1});", "object(prop(a,1))"),
    (b"({a});", "object(short(a,a))"),
    (
      b"({default:true,null:false});", "object(prop(default,true),prop(null,false))",
    ),
    (b"({'a':1,2:x,3n:y});", "object(prop('a',1),prop(2,x),prop(3n,y))"),
    (b"({[key]:value});", "object(comp(key,value))"),
    (
      b"({...obj,a,b:[,1],[f()]:{c:2}});", "object(spread(obj),short(a,a),prop(b,array(hole,1)),comp(call(f),object(prop(c,2))))",
    ),
    (
      b"[{a:[]},{b:{c:1}}];", "array(object(prop(a,array())),object(prop(b,object(prop(c,1)))))",
    ),
    (b"({a:b}).x;", "dot(object(prop(a,b)),x)"),
    (
      b"f({a:1},[,],...list);", "call(f,object(prop(a,1)),array(hole),spread(list))",
    ),
    (
      b"import('x',{with:{type:'json'}});", "import('x',object(prop(with,object(prop(type,'json')))))",
    ),
  ]
  for (bytes, expected) in cases {
    for preserve_parens in [false, true] {
      let result = @parser.parse(
        input(bytes),
        lang=JavaScript,
        preserve_parens~,
      )
      assert_false(result.has_errors())
      assert_eq(collection_shape(result.tree, primary(result)), expected)
      result.tree.validate()
    }
  }
  let result = @parser.parse(
    input(b"({a,\\u0062:c,[d]:e});"),
    lang=JavaScript,
    preserve_parens=false,
  )
  assert_false(result.has_errors())
  let tree = result.tree
  let object_node = primary(result)
  let shorthand = tree.child_at(object_node, 0)
  let key = tree.child_at(shorthand, 0)
  let value = tree.child_at(shorthand, 1)
  assert_eq(tree.identifier_role(key), Name)
  assert_eq(tree.identifier_role(value), Reference)
  assert_true(key != value)
  assert_eq(tree.raw_text(key), tree.raw_text(value))
  assert_eq(
    tree.identifier_role(tree.child_at(tree.child_at(object_node, 1), 0)),
    Name,
  )
  assert_eq(
    tree.identifier_role(tree.child_at(tree.child_at(object_node, 2), 0)),
    Reference,
  )
}

///|
test "prototype setters compare decoded names and keep nested and computed roles" {
  let names = [
    "__proto__", "'__proto__'", "\"__proto__\"", "__pr\\u006fto__", "\\u005f_proto__",
    "'__pro\\x74o__'", "'\\u005f_proto__'", "'__pro\\\nto__'",
  ]
  for first in names {
    for second in names {
      let result = @parser.parse(
        input(@utf8.encode("({\{first}:a,\{second}:b});")),
        lang=JavaScript,
      )
      assert_true(result.diagnostics().any(item => item.code == DuplicateProto))
      assert_false(result.diagnostics().any(item => item.code == InvalidAst))
      result.tree.validate()
    }
  }
  for
    bytes in [
      b"({__proto__,__proto__});", b"({['__proto__']:a,['__proto__']:b});", b"({__proto__:null,x:{__proto__:null}});",
      b"({'x\\n':a,'x\\n':b});",
    ] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_false(result.has_errors())
    result.tree.validate()
  }
}

///|
test "collection recovery preserves container boundaries and source budgets" {
  for
    bytes in [
      b"[a b];next();", b"[...];next();", b"[a;next();", b"({,a:1});next();", b"({a:});next();",
      b"({[k]});next();", b"({#x:1});next();", b"({1});next();", b"({a=1});next();",
      b"({m(){return 1;},a:2});", b"({get x(){return 1;},a:2});", b"({a:'\xff',b:2});next();",
      b"({'\\xGG_____':a});", b"({'__pro\\u{110000}':a});",
    ] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_true(result.has_errors())
    assert_false(result.diagnostics().any(item => item.code == InvalidAst))
    result.tree.validate()
  }
  let nested = input(
    @utf8.encode(
      [ for _ in 0..<128 => "[" ].join("") +
      "a" +
      [ for _ in 0..<128 => "]" ].join("") +
      ";",
    ),
  )
  let result = @parser.parse(nested, lang=JavaScript, max_depth=16)
  assert_true(result.diagnostics().any(item => item.code == WorkBudgetExceeded))
  assert_eq(result.tree.node_count(), 1)
  let wide = input(
    @utf8.encode("[" + [ for _ in 0..<128 => "a" ].join(",") + "]"),
  )
  let result = @parser.parse(wide, lang=JavaScript, max_nodes=32)
  assert_true(result.diagnostics().any(item => item.code == NodeBudgetExceeded))
  assert_eq(result.tree.node_count(), 1)
}

///|
test "all keyword object keys and escaped shorthand retain distinct name roles" {
  for id in 0..<@lexer.TOKEN_KIND_COUNT {
    let kind = @lexer.TokenKind::from_id(id.reinterpret_as_uint()).unwrap()
    if kind.is_keyword() {
      let name = @utf8.decode(kind.spelling().unwrap())
      let result = @parser.parse(
        input(@utf8.encode("({\{name}:value});")),
        lang=JavaScript,
        preserve_parens=false,
      )
      assert_false(result.has_errors())
      let property = result.tree.child_at(primary(result), 0)
      assert_eq(
        result.tree.identifier_role(result.tree.child_at(property, 0)),
        Name,
      )
      assert_eq(
        result.tree.identifier_role(result.tree.child_at(property, 1)),
        Reference,
      )
      result.tree.validate()
    }
  }
  for bytes in [b"({\\u0061});", b"({\xe4\xb8\xad});", b"({'\\uD800':value});"] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_false(result.has_errors())
    result.tree.validate()
  }
}

///|
test "array elision and object property triples match independent grammar lists" {
  let arrays = [
    ("a", "a"),
    ("...b", "spread(b)"),
    ("", "hole"),
    ("[c]", "array(c)"),
  ]
  let objects = [
    ("a:x", "prop(a,x)"),
    ("b", "short(b,b)"),
    ("[c]:d", "comp(c,d)"),
    ("...obj", "spread(obj)"),
    ("'s':1", "prop('s',1)"),
  ]
  let mut checked = 0
  for group in 0..<2 {
    let choices = if group == 0 { arrays } else { objects }
    let count = choices.length()
    for code in 0..<(count * count * count) {
      let mut digits = code
      let parts : Array[String] = []
      let expected : Array[String] = []
      let mut final_hole = false
      for _ in 0..<3 {
        let (text, shape) = choices[digits % count]
        digits /= count
        parts.push(text)
        expected.push(shape)
        final_hole = text == ""
      }
      let text = if group == 0 {
        "[" + parts.join(",") + (if final_hole { "," } else { "" }) + "];"
      } else {
        "({" + parts.join(",") + "});"
      }
      let shape = (if group == 0 { "array(" } else { "object(" }) +
        expected.join(",") +
        ")"
      for preserve_parens in [false, true] {
        let result = @parser.parse(
          input(@utf8.encode(text)),
          lang=JavaScript,
          preserve_parens~,
          tokens=code % 2 == 0,
        )
        assert_false(result.has_errors())
        assert_eq(collection_shape(result.tree, primary(result)), shape)
        result.tree.validate()
        checked += 1
      }
    }
  }
  assert_eq(checked, 378)
}
