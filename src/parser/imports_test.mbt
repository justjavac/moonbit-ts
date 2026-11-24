///|
fn import_sources() -> Array[String] {
  [
    "import 'side';", "import main from 'pkg';", "import {} from 'pkg';", "import {a} from 'pkg';",
    "import {a as b,c,d as e,} from 'pkg';", "import * as all from 'pkg';", "import main,* as all from 'pkg';",
    "import main,{a,b as c} from 'pkg';", "import {default as value,class as klass,true as truth,import as imp,export as exp} from 'pkg';",
    "import {'a-b' as name,'' as empty,'\\u{1F600}' as smile} from 'pkg';", "import {as,from,source,defer,type,using} from 'pkg';",
    "import from from 'pkg';", "import as from 'pkg';", "import source from 'pkg';",
    "import defer from 'pkg';", "import data from './data.json' with {type:'json'};",
    "import 'x' with {};", "import {} from 'x' with {};", "import * as ns from 'm' with {'type':'json',mode:'strict',};",
    "import {a as \\u0062} from 'x' with {t\\u0079pe:'json'};", "import {\\u0061} from 'x';",
    "import '\\uD800';", "import '\\u{1F600}';", "import {'𝒜' as 𝒜} from 'λ' with {'𝒜':'\\uD800'};",
    "import '\\u0061' with {type:'\\u{1F600}'};", "import\nmain\nfrom\n'm'\nwith\n{type:'json'}\nlet anchor=1;",
    "import {} from 'm'\nassert.equal(1,1);", "import {a as b}\nfrom\n'm';", "/*lead*/import/*clause*/{a/*name*/as/*alias*/b,}/*from*/from/*source*/'m'/*attrs*/with{/*key*/type:/*value*/'json'/*end*/};let anchor=1;",
    "import {'\\uD83D\\uDE00' as smile} from 'm';", "import {'default' as value} from 'm';",
    "import main,{} from 'm' with {default:'x',true:'y'};", "import {a as b,a as c} from 'm';",
    "import 'a' with {type:'x'};import 'b' with {type:'y'};", "import 'm' with {'é':'x','é':'y','\\uD800':'z','':'empty','\\0':'nul'};",
    "import {\nclass as C,\nfunction as F,\nlet as L,\nreturn as r} from 'm';", "import 'm' with {\nclass:'x',\nfunction:'y',\nlet:'z'};",
  ]
}

///|
test "static imports accept every clause form only in Module under all native table policies" {
  let sources = import_sources()
  let mut policies = 0
  let mut accepted = 0
  for source in sources {
    for source_type in [@parser.SourceType::Module, Script, CommonJs] {
      for preserve_parens in [false, true] {
        for tokens in [false, true] {
          for comments in [false, true] {
            let result = @parser.parse(
              input(@utf8.encode(source)),
              lang=JavaScript,
              source_type~,
              preserve_parens~,
              tokens~,
              comments=if comments { Collect } else { Skip },
            )
            errdefer println(
              "static import policy source=\{source} goal=\{Repr(source_type)}",
            )
            result.tree.validate()
            assert_eq(result.tree.source_type(), source_type)
            if source_type == Module {
              assert_false(
                result.has_errors(),
                msg="\{Repr(result.diagnostics())}",
              )
              accepted += 1
            } else {
              assert_true(result.has_errors())
              assert_true(
                result
                .diagnostics()
                .iter()
                .any(d => d.code == InvalidModuleContext),
              )
            }
            if !tokens {
              assert_eq(result.tokens().length(), 0)
            }
            if !comments {
              assert_eq(result.comments().length(), 0)
            }
            policies += 1
          }
        }
      }
    }
  }
  assert_eq(policies, sources.length() * 24)
  assert_eq(accepted, sources.length() * 8)
  println(
    "static-import-forms sources=\{sources.length()} policies=\{policies} accepted=\{accepted}",
  )
}

///|
test "import payloads retain role-specific nodes raw spans sources UTF16 and ordered presence" {
  let source = @utf8.encode(
    "import d,{plain,'x-y' as renamed,default as def} from './😀' with {type:'json','\\u006dode':'strict'};",
  )
  let result = @parser.parse(input(source), lang=JavaScript, tokens=true)
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  let tree = result.tree
  tree.validate()
  let declaration = tree.child_at(tree.root(), 0)
  guard tree.data(declaration)
    is ImportDeclaration(specifiers, module_source, Present(attributes)) else {
    fail("import fields missing")
  }
  assert_eq(specifiers.length(), 4)
  assert_eq(attributes.length(), 2)
  assert_eq(tree.span(declaration), { start: 0, end: source.length(), })
  assert_eq(tree.child_count(declaration), 7)
  let default = tree.list_at(specifiers, 0)
  guard tree.data(default) is ImportDefaultSpecifier(binding) else {
    fail("missing default")
  }
  assert_eq(tree.raw_text(binding), b"d")
  assert_eq(tree.identifier_role(binding), Binding)
  let plain = tree.list_at(specifiers, 1)
  guard tree.data(plain) is ImportSpecifier(name, binding) else {
    fail("missing unaliased named")
  }
  assert_eq(tree.identifier_role(name), Name)
  assert_eq(tree.identifier_role(binding), Binding)
  assert_eq(tree.span(name), tree.span(binding))
  assert_true(name.raw() != binding.raw())
  assert_eq(tree.raw_text(name), b"plain")
  let quoted = tree.list_at(specifiers, 2)
  guard tree.data(quoted) is ImportSpecifier(name, binding) else {
    fail("missing quoted alias")
  }
  assert_eq(tree.kind(name), StringLiteral)
  assert_eq(tree.raw_text(name), b"'x-y'")
  assert_eq(tree.raw_text(binding), b"renamed")
  let keyword = tree.list_at(specifiers, 3)
  guard tree.data(keyword) is ImportSpecifier(name, binding) else {
    fail("missing keyword alias")
  }
  assert_eq(tree.raw_text(name), b"default")
  assert_eq(tree.identifier_role(name), Name)
  assert_eq(tree.raw_text(binding), b"def")
  let module_token : @lexer.Token = {
    kind: StringLiteral,
    flags: 0U,
    span: tree.span(module_source),
  }
  assert_eq(module_token.string_text(result.source()).units(), [
    46, 47, 0xd83d, 0xde00,
  ])
  guard tree.data(tree.list_at(attributes, 0)) is ImportAttribute(key, value) else {
    fail("missing first attribute")
  }
  assert_eq(tree.identifier_role(key), Name)
  assert_eq(tree.raw_text(key), b"type")
  assert_eq(tree.raw_text(value), b"'json'")
  guard tree.data(tree.list_at(attributes, 1)) is ImportAttribute(key, value) else {
    fail("missing escaped key")
  }
  let token : @lexer.Token = {
    kind: StringLiteral,
    flags: @lexer.HAS_ESCAPE,
    span: tree.span(key),
  }
  assert_eq(token.string_text(result.source()).units(), [109, 111, 100, 101])
  assert_eq(tree.raw_text(value), b"'strict'")
  println(
    "static-import-shape specifiers=4 attributes=2 children=7 unaliased-role-pair=1 utf16-checks=2",
  )
}

///|
test "standard import attributes preserve explicit empty clauses across ASI and missing clauses" {
  for
    (source, present) in [
      ("import 'm';", false),
      ("import {} from 'm';", false),
      ("import 'm' with {};", true),
      ("import d from 'm'\nwith {}\nlet anchor=1;", true),
    ] {
    let result = @parser.parse(input(@utf8.encode(source)), lang=JavaScript)
    assert_false(result.has_errors())
    let declaration = result.tree.child_at(result.tree.root(), 0)
    guard result.tree.data(declaration) is ImportDeclaration(_, _, attributes) else {
      fail("missing import")
    }
    assert_eq(attributes is Present(_), present)
    if attributes is Present(entries) {
      assert_eq(entries.length(), 0)
    }
    assert_eq(
      result.tree.child_count(declaration),
      1 + (if source.has_prefix("import d") { 1 } else { 0 }),
    )
  }
  println("static-import-presence cases=4")
}

///|
test "import bindings attributes and phase candidates reject locally without accepting proposal grammar" {
  let invalid = [
    "import default from 'm';", "import await from 'm';", "import yield from 'm';",
    "import let from 'm';", "import eval from 'm';", "import arguments from 'm';",
    "import {class} from 'm';", "import {a as await} from 'm';", "import {a,a} from 'm';",
    "import b,{a as b} from 'm';", "import * ns from 'm';", "import * as from 'm';",
    "import {'x'} from 'm';", "import {'\\uD800' as x} from 'm';", "import {'\\uDC00' as x} from 'm';",
    "import {1 as x} from 'm';", "import d {a} from 'm';", "import d * as ns from 'm';",
    "import d, from 'm';", "import a from name;", "import 'm' with {type:1};", "import 'm' with {type:true};",
    "import 'm' with {type:obj.value};", "import 'm' with {...attrs};", "import 'm' with {type(){}};",
    "import 'm' with {type:'x',type:'y'};", "import 'm' with [type:'json'];", "import a fr\\u006fm 'm';",
    "import {a a\\u0073 b} from 'm';", "import 'm' w\\u0069th {};", "im\\u0070ort 'm';",
    "import source source from 'm';", "import defer * as ns from 'm';", "import 'm' assert {type:'json'};",
    "import type {a} from 'm';", "import a = require('m');",
  ]
  let mut policies = 0
  for source in invalid {
    for preserve_parens in [false, true] {
      for tokens in [false, true] {
        let result = @parser.parse(
          input(@utf8.encode(source)),
          lang=JavaScript,
          preserve_parens~,
          tokens~,
        )
        errdefer println("invalid static import source=\{source}")
        result.tree.validate()
        assert_true(result.has_errors())
        assert_false(
          result
          .diagnostics()
          .iter()
          .any(d => {
            d.code is (NodeBudgetExceeded | WorkBudgetExceeded | InvalidAst)
          }),
        )
        policies += 1
      }
    }
  }
  assert_eq(policies, invalid.length() * 4)
  println(
    "static-import-negative sources=\{invalid.length()} policies=\{policies}",
  )
}

///|
test "canonical import attribute duplicates compare UTF16 code units with exact offending key spans" {
  let duplicates = [
    "type:'x','type':'y'", "type:'x','t\\u0079pe':'y'", "t\\u0079pe:'x','\\u0074ype':'y'",
    "λ:'x','\\u03BB':'y'", "𝒜:'x','\\u{1D49C}':'y'", "'é':'x','\\u0065\\u0301':'y'",
    "'\\uD800':'x','\\u{D800}':'y'", "'\\0':'x','\\x00':'y'", "'😀':'x','\\uD83D\\uDE00':'y'",
    "type:'x','ty\\\npe':'y'",
  ]
  let mut policies = 0
  for entries in duplicates {
    let source = "import 'm' with {" + entries + "};let anchor=1;"
    for tokens in [false, true] {
      let result = @parser.parse(
        input(@utf8.encode(source)),
        lang=JavaScript,
        tokens~,
      )
      result.tree.validate()
      assert_eq(result.diagnostics().length(), 1, msg=source)
      assert_eq(result.diagnostics()[0].code, DuplicateImportAttribute)
      let declaration = result.tree.child_at(result.tree.root(), 0)
      guard result.tree.data(declaration)
        is ImportDeclaration(_, _, Present(attributes)) else {
        fail("missing duplicate attribute list")
      }
      let second = result.tree.list_at(attributes, 1)
      guard result.tree.data(second) is ImportAttribute(key, _) else {
        fail("missing second key")
      }
      assert_eq(result.diagnostics()[0].span, result.tree.span(key))
      assert_eq(result.tree.child_count(result.tree.root()), 2)
      policies += 1
    }
  }
  assert_eq(policies, 20)
  println(
    "static-import-attribute-duplicates sources=10 policies=20 canonical-spans=20",
  )
}

///|
test "static module diagnostics retain precise byte spans codes and expected-token parameters" {
  let cases : Array[(String, @diagnostics.Code, Int32, Int32, String)] = [
    ("import * ns from 'm';", ExpectedToken, 9, 11, "'as'"),
    ("import {a as} from 'm';", InvalidBindingIdentifier, 12, 13, ""),
    ("import {'x'} from 'm';", ExpectedToken, 11, 12, "'as'"),
    ("import {class} from 'm';", InvalidBindingIdentifier, 8, 13, ""),
    ("import await from 'm';", InvalidBindingIdentifier, 7, 12, ""),
    ("import {a,a} from 'm';", DuplicateBinding, 10, 11, ""),
    ("import 'm' with {type:1};", InvalidImportAttribute, 22, 23, ""),
    (
      "import 'm' with {type:'j',type:'k'};",
      DuplicateImportAttribute,
      26,
      30,
      "",
    ),
    ("import {a a\\u0073 b} from 'm';", ExpectedToken, 10, 17, "'as'"),
    ("import 'm' w\\u0069th {};", ExpectedToken, 11, 20, "'with'"),
    ("import {'\\uD800' as x} from 'm';", InvalidModuleExportName, 8, 16, ""),
  ]
  let mut checks = 0
  for (source, code, start, end, parameter) in cases {
    let result = @parser.parse(input(@utf8.encode(source)), lang=JavaScript)
    result.tree.validate()
    assert_eq(result.diagnostics().length(), 1, msg=source)
    let diagnostic = result.diagnostics()[0]
    assert_eq(diagnostic.code, code, msg=source)
    assert_eq(diagnostic.span, { start, end, }, msg=source)
    assert_eq(
      diagnostic.parameters(),
      if parameter == "" {
        []
      } else {
        [@diagnostics.Parameter::Text(parameter)]
      },
    )
    checks += 1
  }
  println(
    "static-import-diagnostic anchors=\{checks} exact-codes-spans-parameters=\{checks}",
  )
}

///|
test "static imports in blocks functions class frames and single-statement bodies preserve later roots" {
  let wrappers = [
    ("{", "}"),
    ("function f(){", "}"),
    ("async function f(){", "}"),
    ("function* f(){", "}"),
    ("const f=()=>{", "};"),
    ("const o={m(){", "}};"),
    ("class C{m(){", "}}"),
    ("class C{static{", "}}"),
    ("class C{x=()=>{", "};}"),
    ("if(true)", ""),
    ("while(false)", ""),
    ("for(;;)", ""),
    ("label:", ""),
    ("switch(1){case 1:", "}"),
    ("try{", "}finally{}"),
    ("for(let f=()=>{", "};false;){break;}"),
  ]
  let mut policies = 0
  for (prefix, suffix) in wrappers {
    let source = prefix + "import 'm';" + suffix + "let anchor=1;"
    for source_type in [@parser.SourceType::Module, Script, CommonJs] {
      for preserve_parens in [false, true] {
        let result = @parser.parse(
          input(@utf8.encode(source)),
          lang=JavaScript,
          source_type~,
          preserve_parens~,
        )
        errdefer println("nested static import source=\{source}")
        result.tree.validate()
        assert_true(
          result.diagnostics().iter().any(d => d.code == InvalidModuleContext),
        )
        let count = result.tree.child_count(result.tree.root())
        let last = result.tree.child_at(result.tree.root(), count - 1)
        guard result.tree.data(last) is VariableStatement(Let, declarations) else {
          fail("following root anchor lost")
        }
        let declaration = result.tree.list_at(declarations, 0)
        guard result.tree.data(declaration) is VariableDeclarator(binding, _) else {
          fail("anchor declarator lost")
        }
        assert_eq(result.tree.raw_text(binding), b"anchor")
        policies += 1
      }
    }
  }
  assert_eq(policies, 96)
  println("static-import-context wrappers=16 policies=96 root-anchors=96")
}
