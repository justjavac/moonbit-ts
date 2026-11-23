///|
/// Check a complete independently specified recovery program without hiding errors.
///
/// The caller separately checks diagnostic and comment tables. Successful
/// snapshots continue to use the stricter no-errors snapshot entry points.
pub fn verify_recovery_program(
  result : @parser.ParseResult,
  program : Json,
) -> Unit raise {
  assert_true(result.has_errors())
  result.tree.validate()
  verify_node(result, result.tree.root(), program)
}
