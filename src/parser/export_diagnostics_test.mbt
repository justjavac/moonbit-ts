///|
test "export diagnostics retain exact byte spans codes and token parameters" {
  let cases : Array[(String, String, String, @diagnostics.Code, String)] = [
    ("export {", "class", "};", InvalidExportReference, ""),
    ("export {", "await", "};", InvalidExportReference, ""),
    ("export {a as", "}", ";", ExpectedToken, "an identifier or string literal"),
    ("export {} ", "with", " {};", InvalidExportAttributes, ""),
    ("export * from ", "1", ";", InvalidModuleSpecifier, ""),
    (
      "export {'𝒜' as 'λ'} from 'm' with {type:",
      "1",
      "};",
      InvalidImportAttribute,
      "",
    ),
    ("export {'", "\\uD800", "'} from 'm';", InvalidModuleExportName, ""),
    ("export ", "d\\u0065fault", " 1;", ExpectedToken, "'default'"),
    ("export * ", "a\\u0073", " ns from 'm';", ExpectedToken, "'as'"),
    ("export * ", "fr\\u006fm", " 'm';", ExpectedToken, "'from'"),
    ("export * from 'm' ", "w\\u0069th", " {};", ExpectedToken, "'with'"),
  ]
  let mut checks = 0
  for (prefix, bad, suffix, code, parameter) in cases {
    let source = prefix + bad + suffix
    let result = @parser.parse(export_test_source(source), lang=JavaScript)
    result.tree.validate()
    assert_eq(result.diagnostics().length(), 1, msg=source)
    let diagnostic = result.diagnostics()[0]
    assert_eq(diagnostic.code, code, msg=source)
    let start = @utf8.encode(prefix).length()
    let end = start + @utf8.encode(bad).length()
    // ModuleExportName diagnoses its entire StringLiteral, including both quotes.
    assert_eq(
      diagnostic.span,
      if code == InvalidModuleExportName {
        { start: start - 1, end: end + 1, }
      } else {
        { start, end, }
      },
      msg=source,
    )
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
  assert_eq(checks, 11)
  println("static-export-diagnostics exact-codes-spans-parameters=11")
}

///|
test "export forms in nested frames and single statement positions diagnose the export token and retain roots" {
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
  let mut checks = 0
  for (prefix, suffix) in wrappers {
    for
      form in [
        "export {a} from 'm';", "export * as ns from 'm' with {};", "export default function(){}",
        "export let x=1;",
      ] {
      for source_type in [@parser.SourceType::Module, Script, CommonJs] {
        for preserve_parens in [false, true] {
          let result = @parser.parse(
            export_test_source(prefix + form + suffix + "let anchor=1;"),
            lang=JavaScript,
            source_type~,
            preserve_parens~,
          )
          errdefer println("nested export source=\{prefix+form+suffix}")
          result.tree.validate()
          let position = @utf8.encode(prefix).length()
          let contexts = result
            .diagnostics()
            .iter()
            .filter(d => d.code == InvalidModuleContext)
            .collect()
          assert_eq(contexts.length(), 1)
          assert_eq(contexts[0].span, { start: position, end: position + 6, })
          let tree = result.tree
          let last = tree.child_at(
            tree.root(),
            tree.child_count(tree.root()) - 1,
          )
          guard tree.data(last) is VariableStatement(Let, entries) else {
            fail("following export anchor lost")
          }
          guard tree.data(tree.list_at(entries, 0))
            is VariableDeclarator(name, _) else {
            fail("export anchor declarator lost")
          }
          assert_eq(tree.raw_text(name), b"anchor")
          checks += 1
        }
      }
    }
  }
  assert_eq(checks, 384)
  println(
    "static-export-context wrappers=16 forms=4 exact-keyword-spans=384 root-anchors=384",
  )
}
