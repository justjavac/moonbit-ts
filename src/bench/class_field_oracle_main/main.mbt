///|
/// Validate whole pinned sources against complete independent member snapshots.
async fn main {
  let (manifest, path) = match @env.args()[1:] {
    [path] => ("third_party/yuku_class_fields/manifest.json", path)
    [manifest, path] => (manifest, path)
    _ => abort("class_field_oracle_main [manifest.json] <new-report.json>")
  }
  assert_false(@fs.exists(path))
  guard @json.parse(@fs.read_file(manifest).text())
    is {
      "task": String(task),
      "commit": String(commit),
      "cases": Array(cases),
      "deferred": Array(deferred),
      ..
    } else {
    abort("missing complete class field fixtures")
  }
  assert_true(task == "P2-04.02" || task == "P2-04.03")
  let records : Array[Json] = []
  let mut shapes = 0
  let mut round_trips = 0
  for entry in cases {
    guard entry
      is {
        "source": String(source_path),
        "snapshot": String(snapshot_path),
        "source_type": String(goal),
        "expected_accepted": True,
        "required_task": String(required),
        ..
      } else {
      abort("invalid whole field-only registration")
    }
    assert_eq(required, task)
    let source = @ts.SourceText(
      @fs.read_file(source_path).binary(),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let expected = @exprcheck.byte_snapshot(
      source,
      @json.parse(@fs.read_file(snapshot_path).text()),
    )
    let source_type : @ts.SourceType = if goal == "module" {
      Module
    } else {
      Script
    }
    for tokens in [false, true] {
      let result = @ts.parse(
        source,
        lang=JavaScript,
        source_type~,
        tokens~,
        preserve_parens=true,
      )
      assert_false(
        result.has_errors(),
        msg="\{source_path} \{Repr(result.diagnostics())}",
      )
      @exprcheck.verify_statement_snapshot(result, expected)
      shapes += 1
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
          preserve_parens=true,
        )
        @exprcheck.verify_round_trip(result, again)
        assert_eq(
          @ts.print(again.tree, comments=again.comments(), compact~),
          output,
        )
        round_trips += 1
      }
      records.push({
        "source": source_path,
        "snapshot": snapshot_path,
        "source_type": goal,
        "tokens": tokens,
        "expected_accepted": true,
        "accepted": !result.has_errors(),
        "complete_snapshot_matched": true,
        "nodes": result.tree.node_count(),
        "source_bytes": source.length(),
        "diagnostics": result.diagnostics().to_owned(),
      })
    }
  }
  assert_eq(cases.length(), 2)
  assert_eq(shapes, 4)
  assert_eq(round_trips, 8)
  let report : Json = {
    "task": task,
    "backend": "native",
    "commit": commit,
    "complete_sources": cases.length(),
    "complete_shape_checks": shapes,
    "semantic_round_trips": round_trips,
    "records": records,
    "deferred": deferred,
    "manifest": manifest,
    "boundary": "Every expected field of two complete original member snapshots is checked after UTF16-to-byte relocation. Unknown, missing or changed fields fail. Other manifests retain full class/private/static/export registrations for their required later tasks; this is not the complete class gate.",
  }
  @fs.write_file(path, report.stringify(indent=2), create_mode=CreateNew)
  println(
    "class-member-fixed task=\{task} sources=2 shapes=4 semantic-round-trips=8 deferred=\{deferred.length()}",
  )
}
