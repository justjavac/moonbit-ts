///|
test "root scanner checkpoint methods load their public owner and remain single use" {
  let source = @ts.SourceText(b"x", file_id=@ts.FileId::from_index(0).unwrap())
  let scanner : @ts.Scanner = @ts.Scanner(source)
  let checkpoint : @ts.Checkpoint = scanner.checkpoint()
  let first = scanner.next()
  scanner.rewind(checkpoint)
  assert_eq(scanner.next(), first)
  try scanner.rewind(checkpoint) catch {
    @ts.CheckpointError::Expired => ()
    _ => fail("wrong root checkpoint error")
  } noraise {
    _ => fail("root checkpoint was reusable")
  }
}
