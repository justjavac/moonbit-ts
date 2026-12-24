///|
test "module expression profiles survive functions arrows methods class islands and NoIn" {
  let valid = [
    "function f(a=import.source('m')){return ()=>import.defer('n',opts);}", "async function* f(){yield import.source(await x);return import.defer(yield y,await z);}",
    "const f=async (a=import.source('m'))=>import.defer(await a);", "const o={m(a=import.source(new.target)){return ()=>import.defer(super.x);},async *g(){yield import.source(await x);}};",
    "class C extends Base{field=import.source(new.target);static field=()=>import.defer(new.target);constructor(){super();import.source(super.x);}static{import.defer(new.target);}}",
    "for (import.source(a in b);;){}for(let x=import.defer(a,b in c);;){}", "function f(a=import.source(function(){return new.target;})){return import.defer(a);}",
    "class C{[import.source('m')](){return ()=>import.defer(super.x);}field=()=>import.source('m');}",
  ]
  let mut checks = 0
  for text in valid {
    for source_type in [@parser.SourceType::Module, Script, CommonJs] {
      for source_phase in [@parser.SourcePhaseImports::Tc39V1, YukuV1] {
        for tokens in [false, true] {
          let result = @parser.parse(
            input(@utf8.encode(text)),
            lang=JavaScript,
            source_type~,
            source_phase~,
            deferred_imports=Tc39V1,
            import_assertions=Legacy2021,
            tokens~,
          )
          errdefer println("module frame \{text} \{Repr(source_type)}")
          assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
          result.tree.validate()
          checks += 1
        }
      }
    }
  }
  for
    text in [
      "export default async function*(a=import.source('m')){yield import.meta;return import.defer(await x);}",
      "export default class extends (import.source(import.meta)){field=import.meta;static{()=>import.meta;}}",
      "function f(a=import.meta){return ()=>import.meta;}class C{[import.meta](){return import.meta;}field=import.meta;static{import.meta;}}",
    ] {
    let result = @parser.parse(
      input(@utf8.encode(text)),
      lang=JavaScript,
      source_phase=Tc39V1,
      deferred_imports=Tc39V1,
      import_assertions=Legacy2021,
    )
    assert_false(
      result.has_errors(),
      msg="\{text}: \{Repr(result.diagnostics())}",
    )
    result.tree.validate()
    checks += 1
  }
  assert_eq(checks, 99)
  println("module-frames ordinary-policies=96 module-islands=3")
}

///|
test "module import meta new target and suspension obey the enclosing grammar frame" {
  let cases : Array[(Bytes, @diagnostics.Code)] = [
    (b"async function f(a=import.source(await x)){}", AwaitInParameters),
    (b"function* f(a=import.defer(yield x)){}", YieldInParameters),
    (b"class C{field=import.source(arguments);}", InvalidFieldArguments),
    (b"class C{static{import.defer(await x);}}", InvalidStaticAwait),
    (b"class C{static{import.source(arguments);}}", InvalidStaticArguments),
    (b"function f(){return import.source(super.x);}", InvalidSuperProperty),
    (b"class C{field=import.defer(super());}", InvalidSuperCall),
  ]
  for (bytes, code) in cases {
    for source_type in [@parser.SourceType::Module, Script, CommonJs] {
      let result = @parser.parse(
        input(bytes),
        lang=JavaScript,
        source_type~,
        source_phase=Tc39V1,
        deferred_imports=Tc39V1,
      )
      result.tree.validate()
      assert_true(
        result.diagnostics().any(d => d.code == code),
        msg="\{Repr(bytes)}: \{Repr(result.diagnostics())}",
      )
      assert_false(result.diagnostics().any(d => d.code == InvalidAst))
    }
  }
  for
    text in [
      "import.meta;", "function f(a=import.meta){return ()=>import.meta;}", "class C{field=import.meta;static{()=>import.meta;}}",
    ] {
    for source_type in [@parser.SourceType::Module, Script, CommonJs] {
      let result = @parser.parse(
        input(@utf8.encode(text)),
        lang=JavaScript,
        source_type~,
        source_phase=Tc39V1,
        deferred_imports=Tc39V1,
      )
      assert_eq(!result.has_errors(), source_type == Module)
      result.tree.validate()
    }
  }
  for source_type in [@parser.SourceType::Module, Script, CommonJs] {
    let result = @parser.parse(
      input(b"import.source(new.target);"),
      lang=JavaScript,
      source_type~,
      source_phase=Tc39V1,
    )
    assert_eq(!result.has_errors(), source_type == CommonJs)
  }
  println(
    "module-frame-errors suspension-homeobject-policies=21 meta-goals=9 new-target-goals=3",
  )
}

///|
test "module versions remain owning metadata on language node work and depth stops and tree adoption" {
  for source_phase in [@parser.SourcePhaseImports::Disabled, Tc39V1, YukuV1] {
    for deferred_imports in [@parser.DeferredImports::Disabled, Tc39V1] {
      for import_assertions in [@parser.ImportAssertions::Disabled, Legacy2021] {
        for
          (lang, max_nodes, max_work, max_depth) in [
            (@parser.Lang::Tsx, 100, 1000, 64),
            (JavaScript, 0, 1000, 64),
            (JavaScript, 100, 1, 64),
            (JavaScript, 100, 1000, 0),
          ] {
          let result = @parser.parse(
            input(b"import.source('m');"),
            lang~,
            declaration_file=lang == Tsx,
            source_type=CommonJs,
            source_phase~,
            deferred_imports~,
            import_assertions~,
            max_nodes~,
            max_work~,
            max_depth~,
          )
          assert_true(result.has_errors())
          result.tree.validate()
          assert_eq(result.source_phase, source_phase)
          assert_eq(result.deferred_imports, deferred_imports)
          assert_eq(result.import_assertions, import_assertions)
          let adopted = @parser.ParseResult::from_tree(
            result.tree,
            source_phase~,
            deferred_imports~,
            import_assertions~,
          )
          assert_eq(adopted.source_phase, source_phase)
          assert_eq(adopted.deferred_imports, deferred_imports)
          assert_eq(adopted.import_assertions, import_assertions)
        }
      }
    }
  }
  println("module-owning-metadata profiles=12 stops=48 adoptions=48")
}
