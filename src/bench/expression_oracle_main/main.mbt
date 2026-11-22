///|
async fn main {
  let manifest = @json.parse(
    @fs.read_file("third_party/yuku_parser/manifest.json").text(),
  )
  guard manifest is { "commit": String(commit), "cases": Array(cases), .. } &&
    cases.length() == 14 else {
    abort("pinned parser references missing")
  }
  let records : Array[Json] = []
  let deferred : Array[Json] = []
  let mut nodes = 0
  for entry in cases {
    guard entry
      is {
        "source": String(path),
        "snapshot": String(snapshot),
        "source_type": String(goal),
        "preserve_parens": preserve,
        ..
      } else {
      abort("invalid pinned fixture entry")
    }
    if path.contains("await-expression-in-non-async-arrow-function") {
      deferred.push({
        "source": path,
        "snapshot": snapshot,
        "owner": "P2-03.07/G2",
        "reason": "P2-03.04 verifies this negative Script diagnostic separately; the upstream drops the invalid statement while MoonBit preserves recovery nodes, so its recovery AST is not counted among the thirteen positive field/span pairs",
      })
      continue
    }
    let source_type : @ts.SourceType = match goal {
      "script" => Script
      "module" => Module
      "commonjs" => CommonJs
      _ => abort("unknown reference source goal")
    }
    let preserve_parens = if preserve is True {
      true
    } else if preserve is False {
      false
    } else {
      abort("invalid preserve_parens")
    }
    let source = @ts.SourceText(
      @fs.read_file(path).binary(),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let result = @ts.parse(
      source,
      lang=JavaScript,
      source_type~,
      preserve_parens~,
      tokens=true,
    )
    let expected = @json.parse(@fs.read_file(snapshot).text())
    @exprcheck.verify_snapshot(result, expected)
    let outputs : Array[Json] = []
    for compact in [false, true] {
      let bytes = @ts.print(result.tree, compact~)
      let again = @ts.parse(
        source.revise(bytes).unwrap(),
        lang=JavaScript,
        source_type~,
        preserve_parens~,
      )
      assert_false(again.has_errors())
      again.tree.validate()
      assert_eq(again.tree.node_count(), result.tree.node_count())
      assert_eq(@ts.print(again.tree, compact~), bytes)
      outputs.push({
        "compact": compact,
        "source_bytes": bytes.length(),
        "nodes": again.tree.node_count(),
        "fixed_point": true,
      })
    }
    nodes += result.tree.node_count()
    records.push({
      "source": path,
      "snapshot": snapshot,
      "source_type": goal,
      "preserve_parens": preserve_parens,
      "nodes": result.tree.node_count(),
      "fields_and_spans": true,
      "round_trips": outputs,
    })
  }
  assert_eq(records.length(), 13)
  assert_eq(deferred.length(), 1)
  let report : Json = {
    "task": "P2-01.10",
    "backend": "native",
    "commit": commit,
    "reference_pairs": 14,
    "checked": records.length(),
    "deferred": deferred,
    "actual_nodes": nodes,
    "round_trips": 26,
    "records": records,
    "boundary": "Each checked expected ESTree field, child list, type and ASCII byte span is asserted against the actual MoonBit tree. TemplateElement maps to its raw content span and checks TV/TRV as exact UTF16 units; CommonJs maps only the upstream program.sourceType to script. The non-async-arrow negative diagnostic is verified separately in P2-03.04; its recovery AST remains P2-03.07/G2 work and is not counted as a positive pair. This does not execute Yuku or claim complete JS grammar.",
  }
  println(report.stringify())
}
