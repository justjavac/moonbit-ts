///|
fn main raise {
  let args = @env.args()
  guard args[1:] is [layout, groups, reserve, samples] else {
    abort(
      "usage: layout_main <typed|soa|interleaved> <groups> <reserve-percent> <samples>",
    )
  }
  let groups = @string.parse_int(groups)
  let reserve = @string.parse_int(reserve)
  let samples = @string.parse_int(samples)
  guard @layout.run(layout, groups, reserve, samples) is Some(report) else {
    abort("invalid layout benchmark arguments")
  }
  println(@json.to_json(report).stringify())
}
