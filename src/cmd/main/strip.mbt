///|
/// Stage complete bytes next to the destination so replacement stays on one volume.
async fn replace_output(path : String, bytes : BytesView) -> Unit {
  let mut directory_end = if path.length() >= 2 && path[1] == ':' {
    2
  } else {
    0
  }
  for i in directory_end..<path.length() {
    if path[i] is ('/' | '\\') {
      directory_end = i + 1
    }
  }
  let nonce = @random.Rand().uint64().to_string(radix=16)
  let temporary = "\{path[:directory_end]}.mbts-\{@env.now()}-\{nonce}.tmp"
  let staged = @fs.open(temporary, mode=WriteOnly, create_mode=CreateNew)
  errdefer (@fs.remove(temporary) catch { _ => () })
  {
    defer staged.close()
    staged.write(bytes)
    staged.sync()
  }
  @fs.rename(temporary, path, replace=true)
}

///|
/// Publish only a successfully erased file and report input byte spans.
async fn run_strip(source : @ts.SourceText, options : Options) -> Unit {
  let result = @ts.strip_types(
    source,
    lang=options.lang,
    source_type=options.source_type,
    declaration_file=options.declaration_file,
    resource_management=options.resource_management,
    source_phase=options.source_phase,
    deferred_imports=options.deferred_imports,
    import_assertions=options.import_assertions,
    max_nodes=options.max_nodes,
    max_extras=options.max_extras,
    max_scratch=options.max_scratch,
    max_work=options.max_work,
    max_depth=options.max_depth,
    max_output=options.max_output,
  )
  guard result.output is Some(bytes) else {
    diagnostics(options.file, result.diagnostics())
    @env.exit(1)
  }
  try {
    match options.output {
      Some(path) => replace_output(path, bytes)
      None => @stdio.stdout.write(bytes)
    }
  } catch {
    error => {
      let destination = options.output.unwrap_or("stdout")
      @stdio.stderr.write("Cannot write \{destination}: \{Repr(error)}\n")
      @env.exit(2)
    }
  }
}
