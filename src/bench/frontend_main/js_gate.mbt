///|
fn describe_file_workload(
  result : @ts.ParseResult,
) -> (Json, UInt64, UInt64) raise {
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  result.tree.validate()
  let output = @ts.print(result.tree, comments=result.comments())
  let ast_checksum = @frontend.checksum(result)
  let output_checksum = @frontend.bytes_checksum(output)
  (
    {
      "nodes": result.tree.node_count(),
      "extras": result.tree.extras_count(),
      "comments": result.comments().length(),
      "tokens": result.tokens().length(),
      "node_reserved_payload_bytes": result.tree.reserved_payload_bytes(),
      "output_bytes": output.length(),
      "ast_checksum": ast_checksum,
      "output_checksum": output_checksum,
    },
    ast_checksum,
    output_checksum,
  )
}

///|
async fn run_file_workload(
  file : String,
  goal : String,
  comments : String,
  token_option : String,
  samples : Int32,
  lang~ : @ts.Lang,
) -> Unit {
  assert_true(samples >= 1 && samples <= 10000)
  let source_type : @ts.SourceType = match goal {
    "module" => Module
    "script" => Script
    "commonjs" => CommonJs
    _ => abort("invalid source goal")
  }
  let policy : @ts.CommentPolicy = match comments {
    "collect" => Collect
    "skip" => Skip
    _ => abort("invalid comments option")
  }
  let tokens = match token_option {
    "on" => true
    "off" => false
    _ => abort("invalid tokens option")
  }
  let bytes = @fs.read_file(file).binary()
  let source = @ts.SourceText(bytes, file_id=@ts.FileId::from_index(0).unwrap())
  let parse = () => {
    @ts.parse(source, lang~, source_type~, comments=policy, tokens~)
  }
  let (result, ast_checksum, output_checksum) = describe_file_workload(parse())
  let measurements = measure_frontend(parse, samples, observe_emit_tree=true)
  assert_eq(measurements[0].checksum, ast_checksum)
  assert_eq(measurements[1].checksum, ast_checksum)
  assert_eq(measurements[2].checksum, ast_checksum ^ output_checksum)
  assert_eq(measurements[3].checksum, ast_checksum ^ output_checksum)
  assert_eq(measurements[4].checksum, ast_checksum * 10UL)
  let report : Json = {
    "schema_version": 1,
    "backend": "native",
    "workload": match lang {
      TypeScript => "ts-annotations-file"
      Jsx => "jsx-file"
      Tsx => "tsx-file"
      _ => "g2-js-file"
    },
    "file": file,
    "language": match lang {
      TypeScript => "ts"
      Jsx => "jsx"
      Tsx => "tsx"
      _ => "js"
    },
    "source_type": goal,
    "comments": comments,
    "tokens": tokens,
    "preserve_parens": true,
    "resource_management": "off",
    "source_phase": "off",
    "deferred_imports": "off",
    "import_assertions": "off",
    "source_bytes": source.length(),
    "input_checksum": @frontend.bytes_checksum(bytes),
    "result": result,
    "measurements": measurements,
  }
  println(report.stringify())
}
