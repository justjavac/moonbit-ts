///|
test "phase and legacy assert printer preserves complete semantic trees comments and fixed points" {
  let sources = [
    "import source data from 'm';", "import source from from 'm';", "import source from 'm';",
    "import defer from 'm';", "import defer * as ns from 'm' with {};", "import('m',{with:{type:'json'}});import.source('m');import.defer('m',opts,);",
    "import.source('m',{with:{type:'json'}},);import.defer('m')?.x;", "import 'm' assert {};",
    "import data from 'm' assert {type:'json','mode':'strict'};", "export * from 'm' assert {};",
    "export * as ns from 'm' assert {type:'json'};", "export {'a-b' as named} from 'm' assert {type:'json'};",
    "import source data from 'm' with {};import source other from 'n' assert {};",
    "function f(a=import.source('m')){return ()=>import.defer('n');}", "export default async function*(){yield import.meta;return import.source(await x);}",
    "class C{[import.source('m')](){return import.meta;}field=()=>import.defer(new.target);static{import.source('m');}}",
    "for (import.source(a in b);;){}", "import 'm' assert // after keyword\n{type:'json'};",
    "export * from 'm' assert /* multi\nline */ {type:'json'};", "/*lead*/import 'm'/*source*/assert//inside\n{/*key*/type/*colon*/:/*value*/'json'/*end*/};",
    "/*a*/import/*b*/source/*c*/data/*d*/from/*e*/'m'/*f*/assert/*g*/{};",
  ]
  let mut trips = 0
  for text in sources {
    for preserve_parens in [false, true] {
      for collect in [false, true] {
        let result = @parser.parse(
          export_print_source(text),
          lang=JavaScript,
          source_phase=YukuV1,
          deferred_imports=Tc39V1,
          import_assertions=Legacy2021,
          preserve_parens~,
          comments=if collect { Collect } else { Skip },
        )
        assert_false(
          result.has_errors(),
          msg="\{text}: \{Repr(result.diagnostics())}",
        )
        for compact in [false, true] {
          errdefer println(
            "module print \{text} compact=\{compact} comments=\{collect}",
          )
          let output = @codegen.print(
            result.tree,
            compact~,
            comments=result.comments(),
          )
          let again = @parser.parse(
            result.source().revise(output).unwrap(),
            lang=JavaScript,
            source_phase=YukuV1,
            deferred_imports=Tc39V1,
            import_assertions=Legacy2021,
            preserve_parens~,
            comments=if collect { Collect } else { Skip },
          )
          assert_false(
            again.has_errors(),
            msg="\{Repr(output)}: \{Repr(again.diagnostics())}",
          )
          @exprcheck.verify_round_trip(result, again)
          assert_eq(
            @codegen.print(again.tree, compact~, comments=again.comments()),
            output,
          )
          trips += 1
        }
      }
    }
  }
  assert_eq(trips, 168)
  println("module-printer sources=21 semantic-round-trips=168 fixed-points=168")
}

///|
test "module phase and assertion recovery trees remain rejected by public printer" {
  for
    text in [
      "import.defer();", "import.source('m',opts);", "import defer local from 'm';",
      "import 'm' assert {type:42};",
    ] {
    let result = @parser.parse(
      export_print_source(text),
      lang=JavaScript,
      source_phase=Tc39V1,
      deferred_imports=Tc39V1,
      import_assertions=Legacy2021,
    )
    assert_true(result.has_errors())
    errdefer println("module recovery print source=\{text}")
    result.tree.validate()
    try @codegen.print(result.tree) catch {
      @ast.AstError::InvalidPayload => ()
      error => fail("unexpected module printer error \{Repr(error)}")
    } noraise {
      _ => fail("recovered module syntax was printed")
    }
  }
}
