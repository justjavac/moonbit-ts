///|
fn main raise {
  let sources : Array[(String, Bool, Bool, Bool)] = [
    ("let value=1;", true, true, true),
    ("return;", false, false, true),
    ("new.target;", false, false, true),
    ("await value;", false, true, false),
    ("var await=1;", true, false, true),
    ("function f(){var await=1;}", true, false, true),
    ("import.meta;", false, true, false),
    ("function f(){return new.target;}", true, true, true),
    ("async function f(){return await value;}", true, true, true),
    ("function* f(){yield value;}", true, true, true),
    ("class C{static{return;}}", false, false, false),
    ("class C{static{await value;}}", false, false, false),
    ("class C{x=()=>new.target;}", true, true, true),
    ("for(let C=class{[key in map]=value in map;};;){}", true, true, true),
    ("\"use strict\";with(value){}", false, false, false),
    ("<!-- retained\nlet value=1;", true, false, true),
  ]
  let records : Array[Json] = []
  let mut matches = 0
  for (text, script, module_goal, commonjs) in sources {
    for source_type in [@ts.SourceType::Script, Module, CommonJs] {
      let expected = match source_type {
        Script => script
        Module => module_goal
        CommonJs => commonjs
      }
      let source = @ts.SourceText(
        @utf8.encode(text),
        file_id=@ts.FileId::from_index(0).unwrap(),
      )
      let result = @ts.parse(source, lang=JavaScript, source_type~, tokens=true)
      result.tree.validate()
      assert_eq(result.tree.lang(), result.lang)
      assert_eq(result.tree.source_type(), source_type)
      let accepted = !result.has_errors()
      if accepted == expected {
        matches += 1
      }
      records.push({
        "source": text,
        "source_type": match source_type {
          Script => "script"
          Module => "module"
          CommonJs => "commonjs"
        },
        "expected_accepted": expected,
        "actual_accepted": accepted,
        "acceptance_matched": accepted == expected,
        "root_metadata_available": true,
        "root_data": "\{Repr(result.tree.data(result.tree.root()))}",
        "result_lang": "\{Repr(result.lang)}",
        "diagnostics": result.diagnostics().to_owned(),
        "nodes": result.tree.node_count(),
      })
    }
  }
  let language_records : Array[Json] = []
  for lang in [@ts.Lang::JavaScript, Jsx, TypeScript, Tsx] {
    for source_type in [@ts.SourceType::Script, Module, CommonJs] {
      let source = @ts.SourceText(
        b"let value=1;",
        file_id=@ts.FileId::from_index(0).unwrap(),
      )
      let result = @ts.parse(source, lang~, source_type~)
      result.tree.validate()
      assert_eq(result.lang, lang)
      assert_eq(result.source_type, source_type)
      assert_eq(result.tree.lang(), lang)
      assert_eq(result.tree.source_type(), source_type)
      language_records.push({
        "lang": "\{Repr(lang)}",
        "source_type": "\{Repr(source_type)}",
        "actual_accepted": !result.has_errors(),
        "root_metadata_available": true,
        "root_data": "\{Repr(result.tree.data(result.tree.root()))}",
        "diagnostics": result.diagnostics().to_owned(),
      })
    }
  }
  let adoption_records : Array[Json] = []
  let original = @ts.parse(
    @ts.SourceText(b"let value=1;", file_id=@ts.FileId::from_index(0).unwrap()),
    lang=JavaScript,
    source_type=Module,
  )
  for lang in [@ts.Lang::JavaScript, Jsx, TypeScript, Tsx] {
    for source_type in [@ts.SourceType::Script, Module, CommonJs] {
      let rejected = lang != JavaScript || source_type != Module
      let outcome : Json = try
        @ts.ParseResult::from_tree(original.tree, lang~, source_type~)
      catch {
        @ts.AstError::InvalidPayload => {
          assert_true(rejected)
          { "structural_error": true, "error": "InvalidPayload" }
        }
        error => fail("unexpected root adoption error \{Repr(error)}")
      } noraise {
        adopted => {
          assert_false(rejected)
          assert_eq(adopted.lang, original.lang)
          assert_eq(adopted.source_type, original.source_type)
          {
            "structural_error": false,
            "returned_lang": "\{Repr(adopted.lang)}",
            "returned_source_type": "\{Repr(adopted.source_type)}",
          }
        }
      }
      adoption_records.push({
        "original_lang": "JavaScript",
        "original_source_type": "Module",
        "requested_lang": "\{Repr(lang)}",
        "requested_source_type": "\{Repr(source_type)}",
        "expected_structural_error": rejected,
        "outcome": outcome,
        "tree_metadata_available": true,
      })
    }
  }
  let inferred = @ts.ParseResult::from_tree(original.tree)
  assert_eq(inferred.lang, JavaScript)
  assert_eq(inferred.source_type, Module)
  assert_eq(matches, 48)
  println(
    (
      {
        "task": "P2-05.01",
        "baseline_commit": "0a41d1a",
        "backend": "native",
        "phase": "after",
        "sources": sources.length(),
        "checks": records.length(),
        "acceptance_matches": matches,
        "records": records,
        "language_goal_checks": language_records,
        "adoption_checks": adoption_records,
        "inferred_adoption": true,
        "boundary": "Real native results preserve all previously correct goal contexts; Program Lang/SourceType are checked against ParseResult for success and unsupported language trees. Eleven inconsistent external requests reject with structural InvalidPayload; omitted metadata adopts the root. No fixture is executed.",
      } : Json).stringify(),
  )
}
