///|
/// Verify complete pinned export ASTs and retain all complete rejected/deferred inputs.
async fn main {
  guard @env.args()[1:] is [path] else {
    abort("export_oracle_main <new-report.json>")
  }
  assert_false(@fs.exists(path))
  guard @json.parse(
      @fs.read_file("third_party/yuku_exports/manifest.json").text(),
    )
    is {
      "cases": Array(cases),
      "deferred": Array(deferred),
      "commit": String(commit),
      ..
    } else {
    abort("whole exports lock absent")
  }
  let records : Array[Json] = []
  let mut checks = 0
  let mut trips = 0
  let mut rejected = 0
  let mut positives = 0
  for registration in cases {
    guard registration
      is {
        "source": String(input),
        "snapshot": String(snapshot),
        "source_type": String("module"),
        "upstream_accepted": acceptance,
        ..
      } else {
      abort("export registration incomplete")
    }
    assert_true(acceptance is (True | False))
    let wanted = acceptance is True
    let bytes = @fs.read_file(input).binary()
    let source = @ts.SourceText(
      bytes,
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let expected = @exprcheck.byte_snapshot(
      source,
      @json.parse(@fs.read_file(snapshot).text()),
    )
    let actual : Array[Json] = []
    for preserve_parens in [false, true] {
      for tokens in [false, true] {
        let result = @ts.parse(
          source,
          lang=JavaScript,
          source_type=Module,
          preserve_parens~,
          tokens~,
        )
        errdefer println("whole export source=\{input} expected=\{wanted}")
        assert_eq(!result.has_errors(), wanted)
        result.tree.validate()
        if wanted {
          @exprcheck.verify_generated_snapshot(result, expected)
          checks += 1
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
        } else {
          rejected += 1
        }
        actual.push({
          "tokens": tokens,
          "preserve_parens": preserve_parens,
          "accepted": !result.has_errors(),
          "diagnostics": result.diagnostics().map(d => @json.to_json(d)),
          "whole_snapshot_verified": wanted,
        })
      }
    }
    if wanted {
      positives += 1
    }
    records.push({
      "registration": registration,
      "complete_source": @fs.read_file(input).text(),
      "snapshot": snapshot,
      "checks": actual,
    })
  }
  @fs.write_file(
    path,
    (
      {
        "task": "P2-05.03",
        "backend": "native",
        "commit": commit,
        "complete_sources": cases.length(),
        "positive_complete_sources": positives,
        "exact_checks": checks,
        "semantic_round_trips": trips,
        "complete_negative_policy_checks": rejected,
        "records": records,
        "deferred": deferred,
        "boundary": "Whole original sources and snapshots retained. Positive cases compare all AST fields, byte spans, roles and tables; negative cases compare acceptance and preserve native diagnostics separately, without claiming identical recovery trees. Deferred mixed dependencies remain complete.",
      } : Json).stringify(indent=2),
    create_mode=CreateNew,
  )
  println(
    "Verified whole export sources=\{cases.length()} positive=\{positives} exact=\{checks} round-trips=\{trips} negative-policies=\{rejected}",
  )
}
