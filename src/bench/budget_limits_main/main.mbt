///|
fn main raise {
  let reverse = match @env.args()[1:] {
    [] => false
    ["reverse"] => true
    _ => abort("budget_limits_main [reverse]")
  }
  let records : Array[Json] = []
  for scale in [1, 32, 256] {
    for
      name in [
        "nodes", "extras", "scratch", "replay", "admission", "depth", "regexp",
      ] {
      let fixture = @budgets.fixture(name, scale)
      for tokens in (if reverse { [true, false] } else { [false, true] }) {
        let calibration = fixture.parse(tokens)
        let checksum = fixture.consume(calibration)
        let core = @support.measure(
          "parse-core",
          () => fixture.parse(tokens),
          result => fixture.consume(result),
          samples=100,
        ).unwrap()
        let complete = @support.measure(
          "parse-consume-release",
          () => fixture.consume(fixture.parse(tokens)),
          value => value,
          samples=100,
        ).unwrap()
        records.push({
          "fixture": name,
          "scale": scale,
          "source_utf8": @utf8.decode(fixture.source.bytes()),
          "source_bytes": fixture.source.length(),
          "tokens": tokens,
          "nodes": calibration.tree.node_count(),
          "extras": calibration.tree.extras_count(),
          "diagnostics": calibration.diagnostics(),
          "retained_tokens": calibration.tokens().length(),
          "retained_comments": calibration.comments().length(),
          "result_checksum": checksum.to_string(),
          "measurements": [core, complete],
        })
      }
    }
  }
  println(
    (
      {
        "task": "P2-07.03",
        "backend": "native",
        "reverse_tokens": reverse,
        "raw_samples": 8400,
        "records": records,
        "boundary": "42 current native resource conditions, source prepared before timing, 50 warmups/100 untrimmed samples per core and owning consume-release. Core result survives clock; complete validates/consumes every table/parameter/source and releases inside. These are current bounded failures, not same-function speed ratios against old missing limits.",
      } : Json).stringify(),
  )
}
