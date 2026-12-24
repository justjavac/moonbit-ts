///|
/// Per-iteration clock boundaries preserve correlations between stages.
#derive(ToJson)
priv struct StripPhaseSample {
  parse_input : Double
  plan_and_mask : Double
  parse_output : Double
  compare_runtime : Double
  complete : Double
}

///|
fn profile_strip_iteration(
  source : @ts.SourceText,
  source_type : @ts.SourceType,
  lang : @ts.Lang,
  output_lang : @ts.Lang,
  expected_size : Int32,
) -> StripPhaseSample raise {
  let total = @bench.monotonic_clock_start()
  let (parse_input, plan_and_mask, parse_output, compare_runtime) = {
    let begin_input = @bench.monotonic_clock_start()
    let input = @ts.parse(
      source,
      lang~,
      source_type~,
      tokens=true,
      comments=Skip,
    )
    let parse_input = @bench.monotonic_clock_end(begin_input)
    assert_false(input.has_errors())
    let begin_plan = @bench.monotonic_clock_start()
    let output = @strip.mask_basic(input)
    let plan_and_mask = @bench.monotonic_clock_end(begin_plan)
    let begin_output = @bench.monotonic_clock_start()
    let candidate = @ts.parse(
      @ts.SourceText(output, file_id=source.file_id()),
      lang=output_lang,
      source_type~,
      comments=Skip,
    )
    let parse_output = @bench.monotonic_clock_end(begin_output)
    assert_false(candidate.has_errors())
    let begin_compare = @bench.monotonic_clock_start()
    assert_true(@strip.runtime_difference(input.tree, candidate.tree) is None)
    let compare_runtime = @bench.monotonic_clock_end(begin_compare)
    assert_eq(output.length(), expected_size)
    (parse_input, plan_and_mask, parse_output, compare_runtime)
  }
  let complete = @bench.monotonic_clock_end(total)
  { parse_input, plan_and_mask, parse_output, compare_runtime, complete, }
}

///|
/// Profile inputs for which the first masked candidate preserves runtime structure.
async fn measure_strip_phases(
  file : String,
  goal : String,
  samples : Int32,
) -> Unit {
  assert_true(samples >= 1 && samples <= 1000)
  let bytes = @fs.read_file(file).binary()
  let source = @ts.SourceText(bytes, file_id=@ts.FileId::from_index(0).unwrap())
  let lang : @ts.Lang = if file.has_suffix(".tsx") { Tsx } else { TypeScript }
  let source_type = strip_source_goal(goal)
  let expected = @ts.strip_types(source, lang~, source_type~)
  guard expected.output is Some(output) else {
    fail("missing reference output")
  }
  let parsed = @ts.parse(
    source,
    lang~,
    source_type~,
    tokens=true,
    comments=Skip,
  )
  let ranges = @strip.plan_basic(parsed).length()
  assert_true(ranges > 0)
  assert_eq(@strip.mask_basic(parsed), output)
  for _ in 0..<20 {
    ignore(
      profile_strip_iteration(
        source,
        source_type,
        lang,
        expected.lang,
        output.length(),
      ),
    )
  }
  let raw : Array[StripPhaseSample] = Array(capacity=samples)
  for _ in 0..<samples {
    raw.push(
      profile_strip_iteration(
        source,
        source_type,
        lang,
        expected.lang,
        output.length(),
      ),
    )
  }
  let report : Json = {
    "backend": "native",
    "file": file,
    "unit": "microseconds",
    "input_bytes": bytes.length(),
    "output_bytes": output.length(),
    "output_checksum": @json.to_json(@frontend.bytes_checksum(output)),
    "ranges": ranges,
    "raw_samples": raw,
  }
  println(report.stringify())
}
