///|
/// Invalid CLI input; parsing does not invoke a shell.
priv suberror CliError {
  Usage(String)
}

///|
priv enum FrontendMode {
  Parse
  Print
  Strip
}

///|
/// Concrete command options, validated before opening a file.
priv struct Options {
  file : String
  output : String?
  lang : @ts.Lang
  source_type : @ts.SourceType
  declaration_file : Bool
  resource_management : @ts.ResourceManagement
  source_phase : @ts.SourcePhaseImports
  deferred_imports : @ts.DeferredImports
  import_assertions : @ts.ImportAssertions
  comments : @ts.CommentPolicy
  tokens : Bool
  compact : Bool
  max_nodes : Int32
  max_extras : Int32
  max_scratch : Int32
  max_work : Int32
  max_depth : Int32
  max_output : Int32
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
fn options(
  mode : FrontendMode,
  args : ArrayView[String],
) -> Options raise CliError {
  if args.length() == 0 || args[0].has_prefix("--") {
    raise Usage("Expected one input file.")
  }
  let file = args[0]
  let lower = file.to_lower()
  let mut lang = path_lang(file)
  let mut output = None
  let mut source_type : @ts.SourceType = if lower.has_suffix(".cjs") ||
    lower.has_suffix(".cts") {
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
  let mut max_nodes = 1_000_000
  let mut max_extras = 4_000_000
  let mut max_scratch = 1_000_000
  let mut max_work = 10_000_000
  let mut max_depth = 128
  let mut max_output = 0x7fffffff
  for index = 1; index < args.length(); {
    match args[index] {
      "--summary" if mode is Parse => continue index + 1
      "--tokens" if mode is Parse => {
        tokens = true
        continue index + 1
      }
      "--compact" if mode is Print => {
        compact = true
        continue index + 1
      }
      "-o" | "--output" if mode is Strip => {
        guard args.get(index + 1) is Some(value) &&
          value != "" &&
          !value.has_prefix("--") else {
          raise Usage("Missing value for \{args[index]}.")
        }
        output = Some(value)
        continue index + 2
      }
      "--comments" if mode is Strip => raise Usage("Unknown option --comments.")
      "--max-output" if !(mode is Strip) =>
        raise Usage("Unknown option --max-output.")
      "--lang"
      | "--source-type"
      | "--comments"
      | "--resource-management"
      | "--source-phase"
      | "--deferred-imports"
      | "--import-assertions"
      | "--max-nodes"
      | "--max-extras"
      | "--max-scratch"
      | "--max-work"
      | "--max-depth"
      | "--max-output" => {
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
          "--max-nodes"
          | "--max-extras"
          | "--max-scratch"
          | "--max-work"
          | "--max-depth"
          | "--max-output" => {
            let budget = @string.parse_int(value, radix=10) catch {
              _ => raise Usage("Expected an integer for \{option}.")
            }
            let ceiling = match option {
              "--max-nodes" | "--max-scratch" => 0x0fffffff
              "--max-extras" => 0x1fffffff
              _ => 0x7fffffff
            }
            if budget < 0 || budget > ceiling {
              raise Usage(
                "Value for \{option} must be between 0 and \{ceiling}.",
              )
            }
            match option {
              "--max-nodes" => max_nodes = budget
              "--max-extras" => max_extras = budget
              "--max-scratch" => max_scratch = budget
              "--max-work" => max_work = budget
              "--max-output" => max_output = budget
              _ => max_depth = budget
            }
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
    output,
    lang,
    source_type,
    declaration_file: lang == TypeScript &&
    (
      lower.has_suffix(".d.ts") ||
      lower.has_suffix(".d.mts") ||
      lower.has_suffix(".d.cts")
    ),
    resource_management,
    source_phase,
    deferred_imports,
    import_assertions,
    comments,
    tokens,
    compact,
    max_nodes,
    max_extras,
    max_scratch,
    max_work,
    max_depth,
    max_output,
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
async fn diagnostics(file : String, issues : ArrayView[@ts.Diagnostic]) -> Unit {
  for diagnostic in issues {
    @stdio.stderr.write(
      "\{file}:bytes[\{diagnostic.span.start},\{diagnostic.span.end}): error MBTS\{diagnostic.code.id()}: \{diagnostic.message()}\n",
    )
  }
}

///|
/// Run the selected native frontend command against one file.
async fn run_frontend(
  mode : FrontendMode,
  arguments : ArrayView[String],
) -> Unit {
  let options = options(mode, arguments) catch {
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
  if mode is Strip {
    run_strip(source, options)
    return
  }
  let result = @ts.parse(
    source,
    lang=options.lang,
    source_type=options.source_type,
    declaration_file=options.declaration_file,
    resource_management=options.resource_management,
    source_phase=options.source_phase,
    deferred_imports=options.deferred_imports,
    import_assertions=options.import_assertions,
    comments=options.comments,
    tokens=options.tokens,
    max_nodes=options.max_nodes,
    max_extras=options.max_extras,
    max_scratch=options.max_scratch,
    max_work=options.max_work,
    max_depth=options.max_depth,
  )
  if mode is Parse {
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
    diagnostics(options.file, result.diagnostics())
    @env.exit(1)
  }
  if mode is Print {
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
