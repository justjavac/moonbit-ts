///|
test "trivia replay invalidates retained consumed-token checkpoints and preserves marker stride fields" {
  let scanner = Scanner(
    @source.SourceText(b"/x/", file_id=@source.FileId::from_index(0).unwrap()),
    tokens=true,
  )
  let current = scanner.next()
  let checkpoint = scanner.checkpoint_current(current)
  let mark = scanner.active_checkpoints.unwrap()[0]
  assert_eq(mark.cursor, 1)
  assert_eq(mark.rescan_start, 0)
  assert_true(scanner.rescan(current, JsxText))
  try scanner.preflight_checkpoint(checkpoint) catch {
    CheckpointError::Expired => ()
    _ => fail("wrong trivia replay invalidation")
  } noraise {
    _ => fail("trivia replay retained overwritten checkpoint")
  }
  assert_eq(scanner.active_checkpoints.unwrap().length(), 0)
  println("current-token-checkpoint trivia-replay-invalidations=1")
}
