///|
async fn main {
  guard @json.parse(
      @fs.read_file("third_party/yuku_statements/manifest.json").text(),
    )
    is { "commit": String(commit), "cases": Array(cases), .. } else {
    abort("missing complete statement reference fixtures")
  }
  assert_eq(cases.length(), 12)
  let records : Array[Json] = []
  let mut checked = 0
  let mut nodes = 0
  for entry in cases {
    guard entry
      is {
        "source": String(path),
        "snapshot": String(snapshot),
        "source_type": String(goal),
        ..
      } else {
      abort("invalid statement fixture entry")
    }
    let source_type : @ts.SourceType = match goal {
      "script" => Script
      "commonjs" => CommonJs
      _ => abort("unexpected source goal")
    }
    let source = @ts.SourceText(
      @fs.read_file(path).binary(),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let result = @ts.parse(source, lang=JavaScript, source_type~, tokens=true)
    assert_false(result.has_errors(), msg=path)
    result.tree.validate()
    let expected = @json.parse(@fs.read_file(snapshot).text())
    let verified = try
      @exprcheck.verify_statement_snapshot(result, expected)
    catch {
      error => {
        println("\{path}: \{Repr(error)}")
        false
      }
    } noraise {
      _ => true
    }
    if verified {
      checked += 1
    }
    let outputs : Array[Json] = []
    if verified {
      for compact in [false, true] {
        let output = @ts.print(
          result.tree,
          comments=result.comments(),
          compact~,
        )
        let again = @ts.parse(
          source.revise(output).unwrap(),
          lang=JavaScript,
          source_type~,
        )
        assert_false(again.has_errors(), msg=path)
        again.tree.validate()
        assert_eq(again.tree.node_count(), result.tree.node_count(), msg=path)
        assert_eq(again.comments().length(), result.comments().length())
        assert_eq(
          @ts.print(again.tree, comments=again.comments(), compact~),
          output,
        )
        outputs.push({
          "compact": compact,
          "nodes": again.tree.node_count(),
          "comments": again.comments().length(),
          "fixed_point": true,
        })
      }
    }
    nodes += result.tree.node_count()
    records.push({
      "source": path,
      "snapshot": snapshot,
      "source_type": goal,
      "nodes": result.tree.node_count(),
      "verified": verified,
      "round_trips": outputs,
    })
  }
  let report : Json = {
    "backend": "native",
    "task": "P2-02.06",
    "commit": commit,
    "pairs": cases.length(),
    "checked": checked,
    "actual_nodes": nodes,
    "round_trips": checked * 2,
    "records": records,
  }
  println(report.stringify())
  assert_eq(checked, 12, msg="complete statement reference adapter required")
}
