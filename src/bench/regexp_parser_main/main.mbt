///|
fn field(value : Json, key : String) -> Json raise {
  guard value is Object(fields) && fields.get(key) is Some(result) else {
    fail("field absent: " + key)
  }
  result
}

///|
fn boolean(value : Json) -> Bool raise {
  match value {
    True => true
    False => false
    _ => fail("boolean absent")
  }
}

///|
fn observe(entry : Json, index : Int32) -> Json raise {
  guard field(entry, "source") is String(text) else { fail("source absent") }
  let source_type : @ts.SourceType = match field(entry, "source_type") {
    String("Module") => Module
    String("Script") => Script
    String("CommonJs") => CommonJs
    _ => fail("source goal absent")
  }
  let source = @ts.SourceText(
    @utf8.encode(text),
    file_id=@ts.FileId::from_index(index).unwrap(),
    generation=@ts.Generation::from_raw(91UL),
  )
  let collect = boolean(field(entry, "comments"))
  let tokens = boolean(field(entry, "tokens"))
  let result = @ts.parse(
    source,
    lang=JavaScript,
    source_type~,
    comments=if collect { Collect } else { Skip },
    tokens~,
    preserve_parens=boolean(field(entry, "preserve_parens")),
    max_work=1000000,
  )
  result.tree.validate()
  let pending = [result.tree.root()]
  let literals : Array[Json] = []
  let literal_ids : Array[@ts.NodeId] = []
  let mut checksum = 0UL
  for ;; {
    guard pending.pop() is Some(id) else { break }
    let span = result.tree.span(id)
    checksum += result.tree.kind(id).id().to_uint64() * 17UL +
      span.start.to_uint64() +
      span.end.to_uint64()
    if result.tree.data(id) is RegExpLiteral(pattern, flags) {
      let raw = result.source().slice(pattern).unwrap()
      let values : Array[Json] = []
      for byte in raw {
        values.push(@json.to_json(byte.to_int()))
        checksum += byte.to_uint64()
      }
      literals.push({
        "start": pattern.start,
        "end": pattern.end,
        "flags": flags,
        "token_start": span.start,
        "token_end": span.end,
        "recovered": (result.tree.flags(id) & @ast.RECOVERED) != 0U,
        "raw_bytes": values,
      })
      literal_ids.push(id)
    }
    for child in 0..<result.tree.child_count(id) {
      pending.push(
        result.tree.child_at(id, result.tree.child_count(id) - child - 1),
      )
    }
  }
  let issues = result.diagnostics()
  let diagnostics : Array[Json] = []
  for issue in issues {
    let parameters : Array[Json] = []
    for parameter in issue.parameters() {
      parameters.push(
        match parameter {
          Number(value) => @json.to_json(value)
          Text(value) => @json.to_json(value)
        },
      )
    }
    diagnostics.push({
      "code": issue.code.id(),
      "parameters": parameters,
      "start": issue.span.start,
      "end": issue.span.end,
    })
    ignore(source.slice(issue.span).unwrap())
  }
  let children = result.tree.child_count(result.tree.root())
  let tail = if children == 0 {
    "Absent"
  } else {
    "\{Repr(result.tree.kind(result.tree.child_at(result.tree.root(), children - 1)))}"
  }
  let revision = source.revise(b"let replacement=1;").unwrap()
  assert_eq(revision.generation().raw(), 92UL)
  assert_false(@ts.parse(revision, lang=JavaScript, source_type~).has_errors())
  assert_eq(result.source().generation().raw(), 91UL)
  assert_eq(result.source().bytes(), @utf8.encode(text)[:])
  for id in literal_ids {
    guard result.tree.data(id) is RegExpLiteral(pattern, _) else {
      fail("old literal changed")
    }
    checksum += result.source().slice(pattern).unwrap().length().to_uint64()
  }
  assert_eq(issues.length(), result.diagnostics().length())
  result.tree.validate()
  {
    "index": index,
    "has_errors": result.has_errors(),
    "literals": literals,
    "diagnostics": diagnostics,
    "tail": tail,
    "source_bytes": result.source().length(),
    "file_id": result.source().file_id().raw(),
    "generation": result.source().generation().raw().to_string(),
    "revision_generation": revision.generation().raw().to_string(),
    "comments": result.comments().length(),
    "tokens": result.tokens().length(),
    "retained_diagnostics": issues.length(),
    "checksum": checksum.to_string(),
  }
}

///|
async fn main {
  guard @env.args()[1:] is ["oracle", path] else {
    abort("regexp_parser_main oracle <literal-registry.json>")
  }
  guard @json.parse(@fs.read_file(path).text()) is { "cases": Array(cases), .. } else {
    abort("literal cases absent")
  }
  let records : Array[Json] = []
  for index, entry in cases {
    records.push(observe(entry, index))
  }
  println(
    ({ "task": "P2-06.07", "backend": "native", "records": records } : Json).stringify(),
  )
}
