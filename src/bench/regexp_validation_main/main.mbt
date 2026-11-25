///|
fn field(value : Json, key : String) -> Json raise {
  guard value is Object(fields) && fields.get(key) is Some(result) else {
    fail("missing registry field: " + key)
  }
  result
}

///|
fn integer(value : Json) -> Int32 raise {
  guard value is Number(result, ..) &&
    result.is_finite() &&
    result >= 0.0 &&
    result <= 2147483647.0 &&
    result.to_int().to_double() == result else {
    fail("nonnegative integer absent")
  }
  result.to_int()
}

///|
fn bytes(value : Json) -> Bytes raise {
  match value {
    String(text) => @utf8.encode(text)
    Array(raw) => {
      let result : Array[Byte] = []
      for entry in raw {
        let byte = integer(entry)
        assert_true(byte <= 255)
        result.push(byte.to_byte())
      }
      Bytes::from_array(result)
    }
    _ => fail("UTF8 text or explicit source byte vector absent")
  }
}

///|
fn decision(result : @ts.RegExpValidation) -> String {
  match result.status() {
    Valid => "Valid"
    Invalid => "Invalid"
    Limited => "Limited"
  }
}

///|
fn observe(entry : Json, index : Int32) -> Json raise {
  let original = @ts.SourceText(
    bytes(field(entry, "source")),
    file_id=@ts.FileId::from_index(index).unwrap(),
    generation=@ts.Generation::from_raw(71UL),
  )
  let start = integer(field(entry, "start"))
  let end = integer(field(entry, "end"))
  let flags = integer(field(entry, "flags")).reinterpret_as_uint()
  let source_input = @ts.RegExpInput(original, { start, end, }, flags~)
  let limits = field(entry, "limits")
  let result = @ts.validate_regexp(
    source_input,
    max_work=integer(field(limits, "work")),
    max_depth=integer(field(limits, "depth")),
    max_captures=integer(field(limits, "captures")),
  )
  let issues = result.diagnostics()
  let diagnostics : Array[Json] = issues.map(issue => {
    (
      {
        "code": "\{Repr(issue.code)}",
        "start": issue.span.start,
        "end": issue.span.end,
      } : Json)
  })
  let raw = result.input().raw()
  let raw_values : Array[Json] = []
  for byte in raw {
    raw_values.push(@json.to_json(byte.to_int()))
  }
  let revision = original.revise(b"replacement").unwrap()
  assert_eq(revision.generation().raw(), 72UL)
  assert_eq(result.input().source().generation().raw(), 71UL)
  assert_eq(
    result.input().source().file_id().raw(),
    index.reinterpret_as_uint(),
  )
  assert_eq(result.input().flags(), flags)
  assert_eq(result.input().span(), { start, end, })
  assert_eq(result.input().raw(), original.slice({ start, end, }).unwrap())
  // Retained diagnostic views and input survive another source revision/validation.
  let newer = @ts.RegExpInput(
    revision,
    { start: 0, end: revision.length(), },
    flags~,
  )
  assert_eq(
    @ts.validate_regexp(newer, max_work=10000, max_depth=4, max_captures=0).status(),
    Valid,
  )
  assert_eq(issues.length(), result.diagnostics().length())
  {
    "index": index,
    "status": decision(result),
    "captures": result.captures(),
    "work": result.work(),
    "peak_depth": result.peak_depth(),
    "diagnostics": diagnostics,
    "source_bytes": original.length(),
    "input_bytes": raw.length(),
    "raw_bytes": raw_values,
    "start": start,
    "end": end,
    "flags": flags,
    "file_id": result.input().source().file_id().raw(),
    "generation": result.input().source().generation().raw().to_string(),
    "revision_generation": revision.generation().raw().to_string(),
    "retained_diagnostics": issues.length(),
  }
}

///|
async fn main {
  guard @env.args()[1:] is ["oracle", path] else {
    abort("regexp_validation_main oracle <full-native-registry.json>")
  }
  guard @json.parse(@fs.read_file(path).text()) is { "cases": Array(cases), .. } else {
    abort("complete validation registry absent")
  }
  let records : Array[Json] = []
  for index, entry in cases {
    records.push(observe(entry, index))
  }
  println(
    ({ "task": "P2-06.06", "backend": "native", "records": records } : Json).stringify(),
  )
}
