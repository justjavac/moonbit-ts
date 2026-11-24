///|
async fn command(expected : Byte) -> Unit {
  let input = @stdio.stdin.read_exactly(1)
  assert_eq(input[0], expected)
}

///|
async fn main {
  let args = @env.args()
  let (parse_args, source_phase, deferred_imports, import_assertions) = match
    args[1:] {
    [
      file,
      comments,
      tokens,
      goal,
      resource,
      source_version,
      defer_version,
      assert_version,
    ] => {
      let source_phase : @ts.SourcePhaseImports = match source_version {
        "off" => Disabled
        "tc39-v1" => Tc39V1
        "yuku-v1" => YukuV1
        _ => abort("invalid memory source-phase version")
      }
      let deferred_imports : @ts.DeferredImports = match defer_version {
        "off" => Disabled
        "tc39-v1" => Tc39V1
        _ => abort("invalid memory deferred-import version")
      }
      let import_assertions : @ts.ImportAssertions = match assert_version {
        "off" => Disabled
        "legacy-2021" => Legacy2021
        _ => abort("invalid memory assertion version")
      }
      (
        [file, comments, tokens, goal, resource],
        source_phase,
        deferred_imports,
        import_assertions,
      )
    }
    remaining =>
      (
        remaining.to_owned(),
        @ts.SourcePhaseImports::Disabled,
        @ts.DeferredImports::Disabled,
        @ts.ImportAssertions::Disabled,
      )
  }
  let (file, comments, tokens, source_type, resource_management) = match
    parse_args[:] {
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
    source_phase~,
    deferred_imports~,
    import_assertions~,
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
