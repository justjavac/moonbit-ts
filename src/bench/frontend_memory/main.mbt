///|
async fn command(expected : Byte) -> Unit {
  let input = @stdio.stdin.read_exactly(1)
  assert_eq(input[0], expected)
}

///|
async fn main {
  let args = @env.args()
  let (file, comments, tokens, source_type, resource_management) = match
    args[1:] {
    [file, comments, tokens] =>
      (
        file,
        comments,
        tokens,
        @ts.SourceType::Module,
        @ts.ResourceManagement::Disabled,
      )
    [file, comments, tokens, goal] | [file, comments, tokens, goal, "off"] => {
      let source_type : @ts.SourceType = match goal {
        "module" => Module
        "script" => Script
        "commonjs" => CommonJs
        _ => abort("invalid memory source goal")
      }
      (file, comments, tokens, source_type, @ts.ResourceManagement::Disabled)
    }
    [file, comments, tokens, goal, "tc39-v1"] => {
      let source_type : @ts.SourceType = match goal {
        "module" => Module
        "script" => Script
        "commonjs" => CommonJs
        _ => abort("invalid memory source goal")
      }
      (file, comments, tokens, source_type, @ts.ResourceManagement::Tc39V1)
    }
    _ =>
      abort(
        "usage: frontend_memory <file> <collect|skip> <on|off> [module|script|commonjs] [off|tc39-v1]",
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
  let owner = @frontend.Retained(
    source,
    source_type~,
    resource_management~,
    comments=policy,
    tokens~,
  )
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
