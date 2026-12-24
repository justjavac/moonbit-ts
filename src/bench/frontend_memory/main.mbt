///|
async fn command(expected : Byte) -> Unit {
  let input = @stdio.stdin.read_exactly(1)
  assert_eq(input[0], expected)
}

///|
/// Sample the owning strip result under the same acknowledged memory protocol.
async fn strip_memory(file : String, goal : String) -> Unit {
  let source_type : @ts.SourceType = match goal {
    "module" => Module
    "script" => Script
    "commonjs" => CommonJs
    _ => abort("invalid memory source goal")
  }
  let lang : @ts.Lang = if file.has_suffix(".tsx") { Tsx } else { TypeScript }
  let input = @fs.read_file(file).binary()
  let source = @ts.SourceText(input, file_id=@ts.FileId::from_index(0).unwrap())
  let input_checksum = @frontend.bytes_checksum(source.bytes())
  @stdio.stdout.write("ready\n")
  command(b'b')
  let output = @ts.strip_types(
      source,
      lang~,
      source_type~,
      declaration_file=file.has_suffix(".d.ts") ||
        file.has_suffix(".d.mts") ||
        file.has_suffix(".d.cts"),
    ).output
  {
    guard output is Some(bytes) else { fail("no stripped memory output") }
    let checksum = @frontend.bytes_checksum(bytes)
    @stdio.stdout.write("built \{bytes.length()} \{checksum}\n")
    command(b'r')
    assert_eq(@frontend.bytes_checksum(bytes), checksum)
  }
  @stdio.stdout.write("released\n")
  command(b'q')
  assert_eq(@frontend.bytes_checksum(source.bytes()), input_checksum)
}

///|
async fn main {
  if @env.args()[1:] is ["strip-cpu", file, rounds, batch_size] {
    strip_cpu_batches(
      file,
      @string.parse_int(rounds),
      @string.parse_int(batch_size),
    )
    return
  }
  if @env.args()[1:] is ["--strip", file, goal] {
    strip_memory(file, goal)
    return
  }
  let (lang, args) : (@ts.Lang, ArrayView[String]) = match @env.args()[1:] {
    ["--typescript", .. args] => (TypeScript, args)
    args => (JavaScript, args)
  }
  let (parse_args, source_phase, deferred_imports, import_assertions) = match
    args {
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
        "usage: frontend_memory [--typescript] <file> <collect|skip> <on|off> [module|script|commonjs] [off|tc39-v1]",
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
    lang~,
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
