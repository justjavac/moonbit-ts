///|
/// Check the entire pinned AST and the explicit upstream/target early-error difference.
async fn main {
  guard @env.args()[1:] is [path] else {
    abort("class_static_oracle_main <new-report.json>")
  }
  assert_false(@fs.exists(path))
  let manifest_path = "third_party/yuku_class_static/manifest.json"
  let manifest = @json.parse(@fs.read_file(manifest_path).text())
  guard manifest
    is {
      "task": String("P2-04.04"),
      "source": String(source_path),
      "snapshot": String(snapshot_path),
      "upstream_accepted": True,
      "target_accepted": False,
      ..
    } else {
    abort("missing pinned static-block diagnostic registration")
  }
  let source = @ts.SourceText(
    @fs.read_file(source_path).binary(),
    file_id=@ts.FileId::from_index(0).unwrap(),
  )
  assert_eq(source.length(), 44)
  let expected = @exprcheck.byte_snapshot(
    source,
    @json.parse(@fs.read_file(snapshot_path).text()),
  )
  let records : Array[Json] = []
  let mut checks = 0
  for tokens in [false, true] {
    for preserve_parens in [false, true] {
      let parsed = @ts.parse(
        source,
        lang=JavaScript,
        source_type=Script,
        tokens~,
        preserve_parens~,
      )
      @exprcheck.verify_statement_snapshot(parsed, expected, target_diagnostics=[
        (@diagnostics.Code::InvalidStaticAwait, { start: 25, end: 30, }),
      ])
      assert_eq(parsed.tree.node_count(), 9)
      let declared = parsed.tree.child_at(parsed.tree.root(), 0)
      guard parsed.tree.data(declared) is ClassDeclaration(_, _, body) else {
        abort("missing full class")
      }
      let block = parsed.tree.child_at(body, 0)
      assert_eq(parsed.tree.kind(block), StaticBlock)
      assert_eq(parsed.tree.flags(block), @ast.RECOVERED)
      assert_eq(parsed.tree.flags(body), @ast.RECOVERED)
      checks += 1
      records.push({
        "source": source_path,
        "snapshot": snapshot_path,
        "tokens": tokens,
        "preserve_parens": preserve_parens,
        "complete_ast_matched": true,
        "upstream_accepted": true,
        "target_accepted": !parsed.has_errors(),
        "diagnostics": parsed.diagnostics().to_owned(),
        "nodes": parsed.tree.node_count(),
      })
    }
  }
  let report : Json = {
    "task": "P2-04.04",
    "backend": "native",
    "manifest": manifest,
    "complete_sources": 1,
    "complete_shape_checks": checks,
    "diagnostic_differences": 1,
    "records": records,
    "boundary": "The entire original accepted Yuku snapshot is compared; one required target error is asserted explicitly. This source is rejected, and its printer is deliberately not invoked as a successful round trip. Positive static/private round trips are recorded separately.",
  }
  @fs.write_file(path, report.stringify(indent=2), create_mode=CreateNew)
  println(
    "Verified complete pinned static-block AST and explicit await diagnostic in \{checks} native policies",
  )
}
