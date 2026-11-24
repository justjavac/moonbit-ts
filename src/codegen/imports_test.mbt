///|
test "static import printer preserves complete semantic fields presence and raw comments in both modes" {
  let sources = [
    "import 'side';", "import d from 'm';", "import {} from 'm';", "import * as ns from 'm';",
    "import d,* as ns from 'm';", "import d,{a,b as c} from 'm';", "import d,{} from 'm';",
    "import {a,b as c,default as value,'x-y' as name,'' as empty} from 'm';", "import {a as a,\\u0062 as b} from 'm';",
    "import {'😀' as smile} from 'λ';", "import 'm' with {};", "import {} from 'm' with {};",
    "import d,{} from 'm' with {};", "import 'm' with {type:'json',mode:'strict'};",
    "import * as ns from 'm'\nwith {'type':'json',};", "import 'm' with {'\\uD800':'\\0','':'\\uDFFF'};",
    "import {as,from,source,defer,type,using} from 'm';", "/*lead*/import/*clause*/{a/*name*/as/*alias*/b,}/*from*/from/*source*/'m'/*attrs*/with{/*key*/type:/*value*/'json'/*end*/};let anchor=1;",
    "import//clause\n{a//name\nas//alias\nb}//from\nfrom//source\n'm'//attrs\nwith{//key\ntype://value\n'json'//end\n};let anchor=1;",
    "import/*one*/{}/*two*/from/*three*/'m'/*four*/with{/*five*/};/*last*/", "import 'm'//before-with\nwith {}\nlet anchor=1;",
    "import 'm'\nassert.equal(1,1);", "import d from 'm';import 'n' with {};const f=async()=>import('n');",
    "import d from 'm';class C extends B{m(){return ()=>new.target;}static{const x=import('n');}}",
  ]
  let mut trips = 0
  for text in sources {
    for preserve_parens in [false, true] {
      for tokens in [false, true] {
        let parsed = @parser.parse(
          source(@utf8.encode(text)),
          lang=JavaScript,
          preserve_parens~,
          tokens~,
        )
        assert_false(parsed.has_errors(), msg=text)
        for compact in [false, true] {
          let output = @codegen.print(
            parsed.tree,
            comments=parsed.comments(),
            compact~,
          )
          let again = @parser.parse(
            parsed.source().revise(output).unwrap(),
            lang=JavaScript,
            preserve_parens~,
            tokens~,
          )
          errdefer println(
            "import printer source=\{text} compact=\{compact} output=\{Repr(output)}",
          )
          assert_false(again.has_errors(), msg="\{Repr(again.diagnostics())}")
          @exprcheck.verify_round_trip(parsed, again)
          assert_eq(
            @codegen.print(again.tree, comments=again.comments(), compact~),
            output,
          )
          trips += 1
        }
      }
    }
  }
  assert_eq(trips, 192)
  println(
    "static-import-printer sources=24 semantic-round-trips=192 fixed-points=192",
  )
}

///|
test "import printing rejects diagnosed declarations illegal goals nesting and output budgets" {
  for
    text in [
      "import await from 'm';", "import {'x'} from 'm';", "import 'm' with {type:1};",
      "import 'm' with {type:'x',type:'y'};", "import a fr\\u006fm 'm';",
    ] {
    let result = @parser.parse(source(@utf8.encode(text)), lang=JavaScript)
    assert_true(result.has_errors())
    try @codegen.print(result.tree) catch {
      @ast.AstError::InvalidPayload => ()
      error => fail("unexpected import print rejection \{Repr(error)}")
    } noraise {
      _ => fail("diagnosed import printed as valid")
    }
  }
  for source_type in [@ast.SourceType::Script, CommonJs, Module] {
    for nested in [false, true] {
      if !nested && source_type == Module {
        continue
      }
      let text = source(b"'m'")
      let builder = @ast.Builder(text)
      let span : @source.Span = { start: 0, end: 3, }
      let module_source = builder.string_literal(span)
      let declaration = builder.import_declaration(
        builder.list([]),
        module_source,
        span,
      )
      let item = if nested {
        builder.block(builder.statement_list([declaration]), span)
      } else {
        declaration
      }
      let tree = builder.finish(
        builder.program(builder.statement_list([item]), span, source_type~),
      )
      tree.validate()
      try @codegen.print(tree) catch {
        @ast.AstError::InvalidPayload => ()
        error => fail("unexpected import goal rejection \{Repr(error)}")
      } noraise {
        _ => fail("illegal import goal or nesting printed")
      }
    }
  }
  let parsed = @parser.parse(
    source(b"import {a as b} from 'm' with {type:'json'};"),
    lang=JavaScript,
  )
  for (max_output, max_depth) in [(8, 512), (4096, 1)] {
    try @codegen.print(parsed.tree, max_output~, max_depth~) catch {
      @ast.AstError::CapacityLimit => ()
      error => fail("unexpected import output budget \{Repr(error)}")
    } noraise {
      _ => fail("import print budget was not enforced")
    }
  }
  println(
    "static-import-print-rejection diagnosed=5 goals-and-nesting=5 budgets=2",
  )
}

///|
test "compact import output keeps explicit empty attributes and canonical optional named clauses" {
  let parsed = @parser.parse(
    source(
      b"import d, { a as b } from 'm' with { type: 'json' }; import {} from 's' with {};",
    ),
    lang=JavaScript,
  )
  assert_false(parsed.has_errors())
  assert_eq(
    @codegen.print(parsed.tree, compact=true),
    b"import d,{a as b} from 'm' with{type:'json'};import 's' with{};",
  )
}
