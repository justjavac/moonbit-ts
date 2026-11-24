///|
/// Verify whole fixed upstream imports, preserving every deferred registration.
async fn main {
  guard @env.args()[1:] is [path] else {
    abort("import_oracle_main <new-report.json>")
  }
  assert_false(@fs.exists(path))
  guard @json.parse(
      @fs.read_file("third_party/yuku_imports/manifest.json").text(),
    )
    is {
      "cases": Array(cases),
      "deferred": Array(deferred),
      "commit": String(commit),
      ..
    } else {
    abort("missing whole import manifest")
  }
  let records : Array[Json] = []
  let mut checks = 0
  let mut trips = 0
  for registration in cases {
    guard registration
      is {
        "source": String(source_path),
        "snapshot": String(snapshot_path),
        "source_type": String("module"),
        ..
      } else {
      abort("invalid fixed import registration")
    }
    let source = @ts.SourceText(
      @fs.read_file(source_path).binary(),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let expected = @exprcheck.byte_snapshot(
      source,
      @json.parse(@fs.read_file(snapshot_path).text()),
    )
    for preserve_parens in [false, true] {
      for tokens in [false, true] {
        let result = @ts.parse(
          source,
          lang=JavaScript,
          source_type=Module,
          preserve_parens~,
          tokens~,
        )
        @exprcheck.verify_generated_snapshot(result, expected)
        let import_node = result.tree.child_at(result.tree.root(), 0)
        guard result.tree.data(import_node) is ImportDeclaration(_, _, Absent) else {
          abort("fixed ordinary defer source changed goal or attributes")
        }
        for compact in [false, true] {
          let output = @ts.print(
            result.tree,
            comments=result.comments(),
            compact~,
          )
          let again = @ts.parse(
            source.revise(output).unwrap(),
            lang=JavaScript,
            source_type=Module,
            preserve_parens~,
            tokens~,
          )
          @exprcheck.verify_round_trip(result, again)
          assert_eq(
            @ts.print(again.tree, comments=again.comments(), compact~),
            output,
          )
          trips += 1
        }
        checks += 1
      }
    }
    records.push({
      "registration": registration,
      "complete_source": @fs.read_file(source_path).text(),
      "whole_snapshot_verified": true,
    })
  }
  let report : Json = {
    "task": "P2-05.02",
    "backend": "native",
    "commit": commit,
    "complete_sources": cases.length(),
    "exact_checks": checks,
    "semantic_round_trips": trips,
    "records": records,
    "deferred": deferred,
    "boundary": "Complete original source and snapshot, with UTF16-to-byte adapter and exact fields/roles; absent versus explicit empty attributes is additionally verified natively because the pinned external AST represents both as empty arrays. Deferred mixed export/proposal/binding sources stay whole and retain their dependencies.",
  }
  @fs.write_file(path, report.stringify(indent=2), create_mode=CreateNew)
  println(
    "Verified \{cases.length()} complete fixed import source, \{checks} exact policy checks and \{trips} semantic round trips",
  )
}
