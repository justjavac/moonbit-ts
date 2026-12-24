///|
/// A whole mixed Program made only from independent grammar/source expectations.
pub struct MixedCase {
  source : Bytes
  expected : Json
  profile : Int32
  import_family : Int32
  export_family : Int32
  variant : Int32
  clauses : Array[String]
  parts : Array[Json]
}

///|
/// Match collector policy without changing the independent Program or byte spans.
pub fn MixedCase::snapshot(self : MixedCase, collect~ : Bool = true) -> Json {
  guard self.expected
    is {
      "program": program,
      "comments": comments,
      "diagnostics": diagnostics,
      ..
    } else {
    abort("complete independent mixed snapshot absent")
  }
  {
    "program": program,
    "comments": if collect {
      comments
    } else {
      Json::array([])
    },
    "diagnostics": diagnostics,
  }
}

///|
fn mixed_relocate(value : Json, offset : Int32) -> Json {
  match value {
    Object(fields) => {
      let moved : Map[String, Json] = Map([])
      for key, child in fields {
        moved[key] = if key is ("start" | "end") {
          guard child is Number(position, ..) else {
            abort("independent mixed coordinate must be numeric")
          }
          Json::number(position + offset.to_double())
        } else {
          mixed_relocate(child, offset)
        }
      }
      Json::object(moved)
    }
    Array(values) =>
      Json::array(values.map(value => mixed_relocate(value, offset)))
    _ => value
  }
}

///|
fn top_bindings(snapshot : Json) -> Map[String, Unit] raise {
  guard snapshot is { "program": { "body": Array(body), .. }, .. } else {
    abort("independent binding scope absent")
  }
  let names : Map[String, Unit] = Map([])
  fn binding(value : Json) -> Unit raise {
    if value is { "name": String(name), .. } {
      assert_false(names.contains(name), msg="duplicate model binding: " + name)
      names[name] = ()
    }
  }
  fn declaration(value : Json) -> Unit raise {
    match value {
      {
        "type": String("VariableDeclaration"),
        "declarations": Array(items),
        ..
      } =>
        for item in items {
          guard item is { "id": id, .. } else {
            abort("variable binding absent")
          }
          binding(id)
        }
      {
        "type": String("FunctionDeclaration" | "ClassDeclaration"),
        "id": id,
        ..
      } => binding(id)
      _ => ()
    }
  }
  for node in body {
    match node {
      {
        "type": String("ImportDeclaration"),
        "specifiers": Array(specifiers),
        ..
      } =>
        for specifier in specifiers {
          guard specifier is { "local": local_name, .. } else {
            abort("import binding absent")
          }
          binding(local_name)
        }
      { "declaration": child, .. } => declaration(child)
      _ => declaration(node)
    }
  }
  names
}

///|
fn disjoint(left : Map[String, Unit], right : Map[String, Unit]) -> Bool {
  left.iter().all(pair => !right.contains(pair.0))
}

///|
priv struct MixedWriter {
  bytes : @buffer.Buffer
  body : Array[Json]
  comments : Array[Json]
  clauses : Array[String]
  parts : Array[Json]
  bindings : Map[String, Unit]
}

///|
fn MixedWriter::append(
  self : MixedWriter,
  source : Bytes,
  snapshot : Json,
  syntax : String,
  label : String,
) -> Unit raise {
  let locals = top_bindings(snapshot)
  assert_true(
    disjoint(locals, self.bindings),
    msg="mixed top bindings overlap: " + label,
  )
  for name, _ in locals {
    self.bindings[name] = ()
  }
  let comment_start = self.bytes.length()
  let text = " part " + label + " λ "
  self.bytes.write_string_utf8("/*" + text + "*/\n")
  self.comments.push({
    "type": "Block",
    "start": comment_start,
    "end": self.bytes.length() - 1,
    "value": text,
  })
  let offset = self.bytes.length()
  guard snapshot
    is {
      "program": {
        "start": Number(0.0, ..),
        "end": Number(end, ..),
        "body": Array(body),
        ..
      },
      "comments": Array([]),
      "diagnostics": Array([]),
      ..
    } else {
    abort("mixed fragment must be complete, with explicit empty tables")
  }
  assert_eq(end, source.length().to_double())
  for node in body {
    self.body.push(mixed_relocate(node, offset))
    self.clauses.push(
      if node is { "attributes": _, .. } {
        syntax
      } else {
        "none"
      },
    )
  }
  self.bytes.write_bytesview(source)
  self.parts.push({
    "label": label,
    "byte_offset": offset,
    "byte_length": source.length(),
    "body_count": body.length(),
    "bindings": locals.iter().map(pair => pair.0).to_array(),
  })
}

///|
fn MixedWriter::finish(
  self : MixedWriter,
  profile : Int32,
  import_family : Int32,
  export_family : Int32,
  variant : Int32,
) -> MixedCase {
  {
    source: self.bytes.to_bytes(),
    expected: {
      "program": {
        "type": "Program",
        "start": 0,
        "end": self.bytes.length(),
        "sourceType": "module",
        "hashbang": null,
        "body": self.body,
      },
      "comments": self.comments,
      "diagnostics": [],
    },
    profile,
    import_family,
    export_family,
    variant,
    clauses: self.clauses,
    parts: self.parts,
  }
}
