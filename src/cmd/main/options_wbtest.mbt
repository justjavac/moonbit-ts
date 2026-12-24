///|
test "native CLI infers all supported extension and source-goal families" {
  let cases : Array[(String, @ts.Lang, @ts.SourceType)] = [
    ("file.JS", JavaScript, Module),
    ("file.mjs", JavaScript, Module),
    ("file.CJS", JavaScript, CommonJs),
    ("file.ts", TypeScript, Module),
    ("file.mts", TypeScript, Module),
    ("file.cts", TypeScript, CommonJs),
    ("file.JSX", Jsx, Module),
    ("file.TSX", Tsx, Module),
  ]
  for (path, lang, source_type) in cases {
    let actual = options(Parse, [path])
    assert_eq(actual.file, path)
    assert_eq(actual.lang, lang)
    assert_eq(actual.source_type, source_type)
    assert_eq(actual.comments, Collect)
    assert_eq(actual.resource_management, Disabled)
    assert_false(actual.tokens || actual.compact)
  }
  assert_true(path_lang("file.json") is None)
  assert_true(usage().contains("--source-type module|script|commonjs"))
}

///|
test "explicit CLI options override extensions and stay scoped to their commands" {
  for
    (name, lang) in [
      ("js", @ts.Lang::JavaScript),
      ("ts", TypeScript),
      ("jsx", Jsx),
      ("tsx", Tsx),
    ] {
    let actual = options(Parse, [
      "input.unknown", "--lang", name, "--tokens", "--summary", "--comments", "skip",
      "--source-type", "script",
    ])
    assert_eq(actual.lang, lang)
    assert_eq(language_name(lang), name)
    assert_eq(actual.source_type, Script)
    assert_eq(actual.comments, Skip)
    assert_true(actual.tokens)
  }
  for
    (name, goal) in [
      ("module", @ts.SourceType::Module),
      ("script", Script),
      ("commonjs", CommonJs),
    ] {
    let actual = options(Print, [
      "input.js", "--source-type", name, "--comments", "collect", "--compact",
    ])
    assert_eq(actual.source_type, goal)
    assert_eq(source_name(goal), name)
    assert_eq(actual.comments, Collect)
    assert_true(actual.compact)
    assert_false(actual.tokens)
  }
}

///|
test "CLI rejects missing files values unknown choices and cross-command flags" {
  let cases : Array[(FrontendMode, Array[String], String)] = [
    (Parse, [], "Expected one input file."),
    (Parse, ["--tokens"], "Expected one input file."),
    (Parse, ["input.js", "--lang"], "Missing value for --lang."),
    (Parse, ["input.js", "--lang", "bad"], "Unknown language bad."),
    (Parse, ["input.js", "--source-type", "bad"], "Unknown source type bad."),
    (Parse, ["input.js", "--comments", "bad"], "Unknown comment policy bad."),
    (
      Parse,
      ["input.js", "--resource-management"],
      "Missing value for --resource-management.",
    ),
    (
      Parse,
      ["input.js", "--resource-management", "latest"],
      "Unknown resource-management version latest.",
    ),
    (Parse, ["input.unknown"], "Unknown file extension; specify --lang."),
    (Parse, ["input.js", "--compact"], "Unknown option --compact."),
    (Print, ["input.js", "--summary"], "Unknown option --summary."),
    (Print, ["input.js", "--tokens"], "Unknown option --tokens."),
    (Parse, ["input.js", "extra.js"], "Unknown option extra.js."),
    (Strip, ["input.ts", "--output"], "Missing value for --output."),
    (Strip, ["input.ts", "-o", "--lang"], "Missing value for -o."),
    (Strip, ["input.ts", "--compact"], "Unknown option --compact."),
    (Strip, ["input.ts", "--comments", "skip"], "Unknown option --comments."),
    (Print, ["input.ts", "-o", "file.js"], "Unknown option -o."),
    (Parse, ["input.ts", "--max-output", "1"], "Unknown option --max-output."),
  ]
  for (mode, arguments, expected) in cases {
    try options(mode, arguments) catch {
      Usage(actual) => assert_eq(actual, expected)
    } noraise {
      _ => fail("invalid CLI arguments were accepted")
    }
  }
}

///|
test "CLI resource-management versions are explicit and independent of source goals" {
  for mode in [Parse, Print, Strip] {
    let disabled = options(mode, ["input.cjs", "--resource-management", "off"])
    assert_eq(disabled.resource_management, Disabled)
    assert_eq(disabled.source_type, CommonJs)
    let selected = options(mode, [
      "input.js", "--resource-management", "tc39-v1",
    ])
    assert_eq(selected.resource_management, Tc39V1)
    assert_eq(selected.source_type, Module)
  }
}

///|
test "strip options select declaration mode, language and output bytes" {
  let declaration = options(Strip, ["file.D.CTS", "--output", "result.cjs"])
  assert_true(declaration.declaration_file)
  assert_eq(declaration.lang, TypeScript)
  assert_eq(declaration.source_type, CommonJs)
  assert_eq(declaration.output, Some("result.cjs"))
  let overridden = options(Strip, [
    "file.d.mts", "--lang", "jsx", "--source-type", "script", "-o", "result.jsx",
    "--max-output", "0",
  ])
  assert_false(overridden.declaration_file)
  assert_eq(overridden.lang, Jsx)
  assert_eq(overridden.source_type, Script)
  assert_eq(overridden.max_output, 0)
  assert_eq(overridden.output, Some("result.jsx"))
}
