///|
fn strip_source_goal(goal : String) -> @ts.SourceType {
  match goal {
    "module" => Module
    "script" => Script
    "commonjs" => CommonJs
    _ => abort("source goal must be module, script, or commonjs")
  }
}

///|
async fn verify_strip_output(
  file : String,
  goal : String,
  output : String,
) -> Unit {
  let bytes = @fs.read_file(file).binary()
  let source = @ts.SourceText(bytes, file_id=@ts.FileId::from_index(0).unwrap())
  let result = @ts.strip_types(
    source,
    lang=if file.has_suffix(".tsx") { Tsx } else { TypeScript },
    source_type=strip_source_goal(goal),
  )
  guard result.output is Some(erased) else {
    fail("type erasure failed for \{file}: \{Repr(result.diagnostics())}")
  }
  @fs.write_file(output, erased, create_mode=CreateNew)
  let report : Json = {
    "source_bytes": bytes.length(),
    "output_bytes": erased.length(),
    "source_type": goal,
    "source_checksum": @json.to_json(@frontend.bytes_checksum(bytes)),
    "output_checksum": @json.to_json(@frontend.bytes_checksum(erased)),
  }
  println(report.stringify())
}

///|
async fn verify_strip_matrix(files : ArrayView[String]) -> Unit {
  let reports : Array[Json] = []
  for path in files {
    guard @json.parse(@fs.read_file(path).text())
      is { "cases": Array(cases), .. } else {
      fail("invalid fixture file: \{path}")
    }
    for item in cases {
      guard item
        is {
          "name": String(name),
          "source": String(text),
          "accepted": accepted,
          ..
        } else {
        fail("invalid fixture case in \{path}")
      }
      let source = @ts.SourceText(
        @utf8.encode(text),
        file_id=@ts.FileId::from_index(0).unwrap(),
      )
      let result = @ts.strip_types(
        source,
        lang=if item is { "filename": String(filename), .. } &&
          filename.has_suffix(".tsx") {
          Tsx
        } else {
          TypeScript
        },
        declaration_file=has_declaration_filename(item),
      )
      if item is { "requires_runtime": True, .. } {
        assert_true(result.output is None, msg=name)
        assert_true(
          result.diagnostics().any(issue => issue.code == UnsupportedSyntax),
          msg=name,
        )
      }
      assert_eq(
        @json.to_json(result.output is Some(_)),
        if item is { "requires_runtime": True, .. } {
          @json.to_json(false)
        } else {
          accepted
        },
        msg="\{path} \{name}: \{Repr(result.diagnostics())}",
      )
      let emitted = if result.output is Some(bytes) {
        let js = @ts.SourceText(bytes, file_id=source.file_id())
        let again = @ts.strip_types(js, lang=result.lang)
        assert_eq(again.output.unwrap(), bytes, msg=name)
        @json.to_json(@frontend.bytes_checksum(bytes))
      } else {
        assert_true(result.diagnostics().length() > 0)
        Json::null()
      }
      reports.push({
        "fixture": path,
        "case": name,
        "output_checksum": emitted,
        "diagnostics": result.diagnostics(),
      })
    }
  }
  let report : Json = { "count": reports.length(), "cases": reports }
  println(report.stringify())
}

///|
async fn measure_strip_output(
  file : String,
  goal : String,
  samples : Int32,
  declaration_file~ : Bool,
) -> Unit {
  let bytes = @fs.read_file(file).binary()
  let source = @ts.SourceText(bytes, file_id=@ts.FileId::from_index(0).unwrap())
  let source_type = strip_source_goal(goal)
  let lang : @ts.Lang = if file.has_suffix(".tsx") { Tsx } else { TypeScript }
  let run = () => {
    @ts.strip_types(source, lang~, source_type~, declaration_file~)
  }
  let output = run()
  guard output.output is Some(emitted) else {
    fail("type erasure failed for \{file}: \{Repr(output.diagnostics())}")
  }
  let checksum = (result : @ts.StripResult) => {
    @frontend.bytes_checksum(result.output.unwrap())
  }
  let parse_strip = @support.measure(
    "parse-strip-core",
    run,
    checksum,
    warmups=20,
    samples~,
  ).unwrap()
  let full = @support.measure(
    "parse-strip-consume-release",
    () => checksum(run()),
    n => n,
    warmups=20,
    samples~,
  ).unwrap()
  assert_eq(parse_strip.checksum, full.checksum)
  let report : Json = {
    "backend": "native",
    "file": file,
    "source_type": goal,
    "source_bytes": source.length(),
    "output_bytes": emitted.length(),
    "source_checksum": @json.to_json(@frontend.bytes_checksum(bytes)),
    "measurements": @json.to_json([parse_strip, full]),
  }
  println(report.stringify())
}

///|
/// Isolate byte consumption and the lifetime of the result in the measured interval.
async fn observe_strip_output(
  file : String,
  goal : String,
  samples : Int32,
) -> Unit {
  let source = @ts.SourceText(
    @fs.read_file(file).binary(),
    file_id=@ts.FileId::from_index(0).unwrap(),
  )
  let lang : @ts.Lang = if file.has_suffix(".tsx") { Tsx } else { TypeScript }
  let source_type = strip_source_goal(goal)
  let run = () => @ts.strip_types(source, lang~, source_type~)
  let measure = (name, operation) => {
    @support.measure(name, operation, value => value, warmups=20, samples~).unwrap()
  }
  let reference = run().output.unwrap()
  let fingerprint = @frontend.bytes_checksum(reference)
  let size = reference.length().to_uint64()
  let output_read = measure("checksum-prebuilt-output", () => {
    @frontend.bytes_checksum(reference)
  })
  let release = measure("strip-length-and-release", () => {
    run().output.unwrap().length().to_uint64()
  })
  let end_to_end = measure("strip-checksum-and-release", () => {
    @frontend.bytes_checksum(run().output.unwrap())
  })
  assert_eq(output_read.checksum, fingerprint)
  assert_eq(end_to_end.checksum, fingerprint)
  assert_eq(release.checksum, size)
  let report : Json = {
    "backend": "native",
    "file": file,
    "source_type": goal,
    "source_bytes": source.length(),
    "output_bytes": reference.length(),
    "measurements": @json.to_json([output_read, release, end_to_end]),
  }
  println(report.stringify())
}

///|
/// Measure line-preserving masking of a preloaded view without parsing it.
async fn measure_strip_mask(file : String, samples : Int32) -> Unit {
  let bytes = @fs.read_file(file).binary()
  let run = () => {
    try! @strip.erase_declaration_file(bytes, max_output=bytes.length())
  }
  let output = run()
  assert_eq(output.length(), bytes.length())
  let measurement = @support.measure(
    "declaration-mask-core",
    run,
    @frontend.bytes_checksum,
    warmups=50,
    samples~,
  ).unwrap()
  let report : Json = {
    "backend": "native",
    "file": file,
    "input_bytes": bytes.length(),
    "input_checksum": @json.to_json(@frontend.bytes_checksum(bytes)),
    "output_bytes": output.length(),
    "measurement": @json.to_json(measurement),
  }
  println(report.stringify())
}
