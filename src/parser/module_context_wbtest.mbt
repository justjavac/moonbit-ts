///|
test "module profiles are immutable through composite checkpoint grammar frames and restored scratch" {
  let sources : Array[Bytes] = [
    b"/*lead*/import source/*a*/from/*b*/from 'm';import.defer('n',opts);let anchor=1;",
    b"export * from 'm' assert {type:'json'};export default function(a=import.source('m')){return ()=>import.defer(new.target);}",
    b"class C{field=import.source(new.target);static{import.defer('m');}}async(import.source('m'));",
    b"import.source('m',);import defer from from 'm';import 'm' assert {type:42};let anchor=1;",
  ]
  let mut rewinds = 0
  for bytes in sources {
    for source_type in [SourceType::Module, Script, CommonJs] {
      let context : Context = {
        ..statement_context(bytes, source_type~),
        source_phase: Tc39V1,
        deferred_imports: Tc39V1,
        import_assertions: Legacy2021,
      }
      let state = context.save_state()
      let tokens = context.scanner.tokens().to_owned()
      let comments = context.scanner.comments().to_owned()
      let marker = context.checkpoint()
      let parsed = context.statement_list(
        in_block=false,
        0,
        modules=source_type == Module,
      )
      assert_true(parsed.body.length() > 0)
      assert_eq(context.depth, 0)
      assert_eq(context.source_phase, Tc39V1)
      assert_eq(context.deferred_imports, Tc39V1)
      assert_eq(context.import_assertions, Legacy2021)
      let work = context.steps
      let nonce = context.checkpoint_nonce
      context.rewind(marker)
      same_parser_state(context, state)
      assert_eq(context.scanner.tokens(), tokens[:])
      assert_eq(context.scanner.comments(), comments[:])
      assert_eq(context.steps, work)
      assert_eq(context.checkpoint_nonce, nonce)
      assert_eq(context.source_phase, Tc39V1)
      assert_eq(context.deferred_imports, Tc39V1)
      assert_eq(context.import_assertions, Legacy2021)
      assert_eq(context.builder.error_node({ start: 0, end: 0, }).raw(), 1U)
      rewinds += 1
    }
  }
  assert_eq(rewinds, 12)
  println("module-transaction whole-sources=4 goals=3 composite-rewinds=12")
}

///|
test "module source phase second lookahead remains charged and restores scanner before a budget stop" {
  let context : Context = {
    ..statement_context(b"source /*lookahead*/ from /*second*/ from 'm';"),
    source_phase: Tc39V1,
    max_scratch: 1_000_000,
    max_steps: 4,
  }
  let state = context.save_state()
  let tokens = context.scanner.tokens().to_owned()
  let comments = context.scanner.comments().to_owned()
  try context.second_lookahead() catch {
    ParseStop::WorkLimit => ()
    error => fail("unexpected module lookahead stop \{Repr(error)}")
  } noraise {
    _ => fail("second token lookup escaped the work budget")
  }
  same_parser_state(context, state)
  assert_eq(context.scanner.tokens(), tokens[:])
  assert_eq(context.scanner.comments(), comments[:])
  assert_eq(context.steps, 4)
  assert_eq(context.scanner.peek().kind, KwFrom)
}

///|
test "arrow rejection identity contains all twelve module profile combinations without growing its slots" {
  let original = statement_context(b"async(import.source(x))")
  let seen : Map[UInt32, Bool] = Map([])
  for source_phase in [SourcePhaseImports::Disabled, Tc39V1, YukuV1] {
    for deferred_imports in [DeferredImports::Disabled, Tc39V1] {
      for import_assertions in [ImportAssertions::Disabled, Legacy2021] {
        let context : Context = {
          ..original,
          source_phase,
          deferred_imports,
          import_assertions,
        }
        let key = context.arrow_key(true)
        assert_false(seen.contains(key.context))
        seen[key.context] = true
        context.reject_arrow(key)
        assert_true(context.arrow_rejected(key))
        for
          different in [
            {
              ..context,
              source_phase: if source_phase == Disabled {
                Tc39V1
              } else {
                Disabled
              },
            },
            {
              ..context,
              deferred_imports: if deferred_imports == Disabled {
                Tc39V1
              } else {
                Disabled
              },
            },
            {
              ..context,
              import_assertions: if import_assertions == Disabled {
                Legacy2021
              } else {
                Disabled
              },
            },
          ] {
          assert_false(different.arrow_rejected(different.arrow_key(true)))
        }
      }
    }
  }
  assert_eq(seen.length(), 12)
  println("module-arrow-keys distinct=12 cross-profile-misses=36")
}
