///|
fn fingerprint(bytes : Bytes) -> UInt64 {
  let mut hash = 14695981039346656037UL
  for byte in bytes {
    hash = (hash ^ byte.to_uint64()) * 1099511628211UL
  }
  hash
}

///|
async fn main {
  guard @env.args()[1:] is [engine, file, batch_text, samples_text, ..] else {
    abort(
      "compare <mizchi|moonbit-tree-sitter> <file> <batch> <samples> [script]",
    )
  }
  let batch = @string.parse_int(batch_text)
  let samples = @string.parse_int(samples_text)
  assert_true(batch > 0 && samples > 0)
  let bytes = @fs.read_file(file).binary()
  let tsx = file.has_suffix(".tsx")
  let parse : () -> Int32 raise = if engine == "mizchi" {
    let source = @utf8.decode(bytes)
    () => {
      let parser = @mizchi.Parser::from_source_with_jsx(source, tsx)
      let ast = parser.parse_module()
      guard ast.grammar_misuses is [] else {
        let count = ast.grammar_misuses.length()
        let reasons = ast.grammar_misuses[:count.min(4)]
        fail("mizchi grammar misuses (\{count}): \{Repr(reasons)}")
      }
      ast.top_level_stmts.length() +
      ast.values.length() +
      ast.funcs.length() +
      ast.interfaces.length() +
      ast.type_aliases.length() +
      ast.classes.length() +
      ast.namespaces.length() +
      ast.enums.length() +
      ast.imports.length()
    }
  } else {
    assert_eq(engine, "moonbit-tree-sitter")
    let language = if tsx {
      @grammar.language_tsx()
    } else {
      @grammar.language_typescript()
    }
    assert_true(
      language.is_parseable(),
      msg="grammar lacks an external scanner",
    )
    let parser = @treesitter.Parser::new()
    parser.set_language(language)
    () => {
      parser.reset()
      let root = parser.parse(bytes[:]).unwrap().root_node()
      assert_false(root.has_error(), msg="tree contains ERROR or MISSING")
      root.named_child_count()
    }
  }
  let items = parse()
  let times : Array[Double] = Array(capacity=samples)
  for i in 0..<(20 + samples) {
    let start = @bench.monotonic_clock_start()
    let mut observed = 0
    for _ in 0..<batch {
      observed += parse()
    }
    let time = @bench.monotonic_clock_end(start) / batch.to_double()
    assert_eq(observed, batch * items)
    if i >= 20 {
      times.push(time)
    }
  }
  let report : Json = {
    "engine": engine,
    "bytes": bytes.length(),
    "input_fnv1a64": fingerprint(bytes).to_string(),
    "root_items": items,
    "batch": batch,
    "samples_us": times,
  }
  println(report.stringify())
}
