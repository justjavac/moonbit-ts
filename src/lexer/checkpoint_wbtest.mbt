///|
test "checkpoint marker storage is lazy and nonce exhaustion cannot wrap identities" {
  let scanner = Scanner(
    @source.SourceText(b"x", file_id=@source.FileId::from_index(0).unwrap()),
  )
  assert_true(scanner.active_checkpoints is None)
  scanner.checkpoint_nonce = 0xffffffffffffffffUL
  try scanner.checkpoint() catch {
    CheckpointError::LimitExceeded => ()
    _ => fail("wrong nonce exhaustion error")
  } noraise {
    _ => fail("checkpoint nonce wrapped")
  }
  assert_true(scanner.active_checkpoints is None)
  scanner.checkpoint_nonce = 0UL
  for _ in 0..<128 {
    let checkpoint = scanner.checkpoint()
    scanner.commit(checkpoint)
  }
  assert_eq(scanner.active_checkpoints.unwrap().length(), 0)
  assert_eq(scanner.checkpoint_nonce, 128UL)
}
