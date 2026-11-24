///|
/// Invalid CLI input; parsing does not invoke a shell.
priv suberror CliError {
  Usage(String)
}

///|
/// Concrete prototype command options, validated before opening a file.
priv struct Options {
  file : String
  lang : @ts.Lang
  source_type : @ts.SourceType
  resource_management : @ts.ResourceManagement
  source_phase : @ts.SourcePhaseImports
  deferred_imports : @ts.DeferredImports
  import_assertions : @ts.ImportAssertions
  comments : @ts.CommentPolicy
  tokens : Bool
  compact : Bool
}

///|
/// Infer path languages while keeping memory parse's explicit language contract.
fn path_lang(path : String) -> @ts.Lang? {
  let path = path.to_lower()
  if path.has_suffix(".tsx") {
    Some(Tsx)
  } else if path.has_suffix(".jsx") {
    Some(Jsx)
  } else if path.has_suffix(".ts") ||
    path.has_suffix(".mts") ||
    path.has_suffix(".cts") {
    Some(TypeScript)
  } else if path.has_suffix(".js") ||
    path.has_suffix(".mjs") ||
    path.has_suffix(".cjs") {
    Some(JavaScript)
  } else {
    None
  }
}

///|
/// Read CLI arguments with explicit supported options and source goals.
fn options(printing : Bool, args : ArrayView[String]) -> Options raise CliError {
  if args.length() == 0 || args[0].has_prefix("--") {
    raise Usage("Expected one input file.")
  }
  let file = args[0]
  let mut lang = path_lang(file)
  let mut source_type : @ts.SourceType = if file.to_lower().has_suffix(".cjs") ||
    file.to_lower().has_suffix(".cts") {
    CommonJs
  } else {
    Module
  }
  let mut comments : @ts.CommentPolicy = Collect
  let mut resource_management : @ts.ResourceManagement = Disabled
  let mut source_phase : @ts.SourcePhaseImports = Disabled
  let mut deferred_imports : @ts.DeferredImports = Disabled
  let mut import_assertions : @ts.ImportAssertions = Disabled
  let mut tokens = false
  let mut compact = false
  for index = 1; index < args.length(); {
    match args[index] {
      "--summary" if !printing => continue index + 1
      "--tokens" if !printing => {
        tokens = true
        continue index + 1
      }
      "--compact" if printing => {
        compact = true
        continue index + 1
      }
      "--lang"
      | "--source-type"
      | "--comments"
      | "--resource-management"
      | "--source-phase"
      | "--deferred-imports"
      | "--import-assertions" => {
        let option = args[index]
        if index + 1 >= args.length() {
          raise Usage("Missing value for \{option}.")
        }
        let value = args[index + 1]
        match option {
          "--lang" =>
            lang = Some(
              match value {
                "js" => JavaScript
                "ts" => TypeScript
                "jsx" => Jsx
                "tsx" => Tsx
                _ => raise Usage("Unknown language \{value}.")
              },
            )
          "--source-type" =>
            source_type = match value {
              "module" => Module
              "script" => Script
              "commonjs" => CommonJs
              _ => raise Usage("Unknown source type \{value}.")
            }
          "--resource-management" =>
            resource_management = match value {
              "off" => Disabled
              "tc39-v1" => Tc39V1
              _ => raise Usage("Unknown resource-management version \{value}.")
            }
          "--source-phase" =>
            source_phase = match value {
              "off" => Disabled
              "tc39-v1" => Tc39V1
              "yuku-v1" => YukuV1
              _ => raise Usage("Unknown source-phase version \{value}.")
            }
          "--deferred-imports" =>
            deferred_imports = match value {
              "off" => Disabled
              "tc39-v1" => Tc39V1
              _ => raise Usage("Unknown deferred-imports version \{value}.")
            }
          "--import-assertions" =>
            import_assertions = match value {
              "off" => Disabled
              "legacy-2021" => Legacy2021
              _ => raise Usage("Unknown import-assertions version \{value}.")
            }
          _ =>
            comments = match value {
              "collect" => Collect
              "skip" => Skip
              _ => raise Usage("Unknown comment policy \{value}.")
            }
        }
        continue index + 2
      }
      value => raise Usage("Unknown option \{value}.")
    }
  }
  let lang = match lang {
    Some(lang) => lang
    None => raise Usage("Unknown file extension; specify --lang.")
  }
  {
    file,
    lang,
    source_type,
    resource_management,
    source_phase,
    deferred_imports,
    import_assertions,
    comments,
    tokens,
    compact,
  }
}

///|
/// Return a stable language label in CLI summaries.
fn language_name(lang : @ts.Lang) -> String {
  match lang {
    JavaScript => "js"
    Jsx => "jsx"
    TypeScript => "ts"
    Tsx => "tsx"
  }
}

///|
/// Return a stable source-goal label in CLI summaries.
fn source_name(source : @ts.SourceType) -> String {
  match source {
    Module => "module"
    Script => "script"
    CommonJs => "commonjs"
  }
}

///|
/// Display byte intervals and messages only after parsing completes.
async fn diagnostics(file : String, result : @ts.ParseResult) -> Unit {
  for diagnostic in result.diagnostics() {
    @stdio.stderr.write(
      "\{file}:bytes[\{diagnostic.span.start},\{diagnostic.span.end}): error MBTS\{diagnostic.code.id()}: \{diagnostic.message()}\n",
    )
  }
}

///|
/// Execute the native file-to-AST or file-to-byte-printer command.
async fn run_frontend(printing : Bool, arguments : ArrayView[String]) -> Unit {
  let options = options(printing, arguments) catch {
    Usage(message) => {
      @stdio.stderr.write(message + "\nUse --help.\n")
      @env.exit(2)
    }
  }
  let bytes = @fs.read_file(options.file).binary() catch {
    error => {
      @stdio.stderr.write("Cannot read \{options.file}: \{Repr(error)}\n")
      @env.exit(2)
    }
  }
  let source = @ts.SourceText(bytes, file_id=@ts.FileId::from_index(0).unwrap())
  let result = @ts.parse(
    source,
    lang=options.lang,
    source_type=options.source_type,
    resource_management=options.resource_management,
    source_phase=options.source_phase,
    deferred_imports=options.deferred_imports,
    import_assertions=options.import_assertions,
    comments=options.comments,
    tokens=options.tokens,
  )
  if !printing {
    let summary : Json = {
      "backend": "native",
      "prototype": true,
      "file": options.file,
      "lang": language_name(result.tree.lang()),
      "source_type": source_name(result.tree.source_type()),
      "resource_management": if result.resource_management == Disabled {
        "off"
      } else {
        "tc39-v1"
      },
      "source_bytes": source.length(),
      "source_phase": match result.source_phase {
        Disabled => "off"
        Tc39V1 => "tc39-v1"
        YukuV1 => "yuku-v1"
      },
      "deferred_imports": if result.deferred_imports == Disabled {
        "off"
      } else {
        "tc39-v1"
      },
      "import_assertions": if result.import_assertions == Disabled {
        "off"
      } else {
        "legacy-2021"
      },
      "nodes": result.tree.node_count(),
      "extras": result.tree.extras_count(),
      "tokens": result.tokens().length(),
      "comments": result.comments().length(),
      "diagnostics": result.diagnostics(),
    }
    @stdio.stdout.write(summary.stringify() + "\n")
  }
  if result.has_errors() {
    diagnostics(options.file, result)
    @env.exit(1)
  }
  if printing {
    let output = @ts.print(
      result.tree,
      comments=result.comments(),
      compact=options.compact,
    ) catch {
      error => {
        @stdio.stderr.write("Cannot print the prototype AST: \{Repr(error)}\n")
        @env.exit(1)
      }
    }
    @stdio.stdout.write(output)
  }
}
