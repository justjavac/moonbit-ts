///|
async fn command(expected : Byte) -> Unit {
  let input = @stdio.stdin.read_exactly(1)
  assert_eq(input[0], expected)
}

///|
async fn main {
  let args = @env.args()
  let (file, comments, tokens, source_type) = match args[1:] {
    [file, comments, tokens] => (file, comments, tokens, @ts.SourceType::Module)
    [file, comments, tokens, "script"] =>
      (file, comments, tokens, @ts.SourceType::Script)
    [file, comments, tokens, "commonjs"] =>
      (file, comments, tokens, @ts.SourceType::CommonJs)
    _ =>
      abort(
        "usage: frontend_memory <file> <collect|skip> <on|off> [script|commonjs]",
      )
  }
  let policy : @ts.CommentPolicy = match comments {
    "collect" => Collect
    "skip" => Skip
    _ => abort("invalid comment policy")
  }
  let tokens = tokens == "on"
  let bytes = @fs.read_file(file).binary()
  let source = @ts.SourceText(bytes, file_id=@ts.FileId::from_index(0).unwrap())
  let owner = @frontend.Retained(source, source_type~, comments=policy, tokens~)
  @stdio.stdout.write("ready\n")
  command(b'b')
  owner.load()
  let checksum = owner.checksum().unwrap()
  @stdio.stdout.write("built \{checksum}\n")
  command(b'r')
  owner.release()
  assert_true(owner.checksum() is None)
  @stdio.stdout.write("released\n")
  command(b'q')
}
