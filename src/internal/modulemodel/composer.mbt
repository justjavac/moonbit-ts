///|
priv enum Name {
  Identifier(String, String)
  Literal(String, Json)
}

///|
/// Byte extents come only from this independent UTF-8 writer's own frontier.
priv struct Composer {
  bytes : @buffer.Buffer
  gap : String
}

///|
fn Composer::write(self : Composer, text : String) -> Unit {
  self.bytes.write_string_utf8(text)
}

///|
fn Composer::offset(self : Composer) -> Int32 {
  self.bytes.length()
}

///|
fn Composer::name(self : Composer, name : Name) -> Json {
  let start = self.offset()
  match name {
    Identifier(raw, cooked) => {
      self.write(raw)
      {
        "type": "Identifier",
        "start": start,
        "end": self.offset(),
        "name": cooked,
      }
    }
    Literal(raw, value) => {
      self.write(raw)
      {
        "type": "Literal",
        "start": start,
        "end": self.offset(),
        "value": value,
        "raw": raw,
      }
    }
  }
}

///|
fn Composer::meta(self : Composer, is_new : Bool) -> Json {
  let start = self.offset()
  let meta = self.name(
    Identifier(
      if is_new {
        "new"
      } else {
        "import"
      },
      if is_new {
        "new"
      } else {
        "import"
      },
    ),
  )
  self.write(self.gap + "." + self.gap)
  let property = self.name(
    Identifier(
      if is_new {
        "target"
      } else {
        "meta"
      },
      if is_new {
        "target"
      } else {
        "meta"
      },
    ),
  )
  {
    "type": "MetaProperty",
    "start": start,
    "end": self.offset(),
    "meta": meta,
    "property": property,
  }
}

///|
fn Composer::in_expression(self : Composer) -> Json {
  let start = self.offset()
  let left = self.name(Identifier("left", "left"))
  self.write(self.gap + "in" + self.gap)
  let right = self.name(Identifier("right", "right"))
  {
    "type": "BinaryExpression",
    "start": start,
    "end": self.offset(),
    "left": left,
    "right": right,
    "operator": "in",
  }
}

///|
fn Composer::call(
  self : Composer,
  phase : String,
  literal : Name,
  mode : Int32,
  flavor : Int32,
) -> Json {
  let start = self.offset()
  self.write("import")
  if phase != "" {
    self.write(self.gap + "." + self.gap + phase)
  }
  self.write(self.gap + "(" + self.gap)
  let source = match flavor {
    1 => self.in_expression()
    2 => self.meta(true)
    3 => self.meta(false)
    _ => self.name(literal)
  }
  let options = if mode >= 2 {
    self.write("," + self.gap)
    match mode {
      2 => self.name(Identifier("opts", "opts"))
      3 => self.name(Literal("0", @json.to_json(0)))
      _ => self.call("", literal, 0, 0)
    }
  } else {
    @json.null
  }
  if mode is (1 | 3 | 4) {
    self.write(",")
  }
  self.write(self.gap + ")")
  {
    "type": "ImportExpression",
    "start": start,
    "end": self.offset(),
    "source": source,
    "options": options,
    "phase": if phase == "" {
      @json.null
    } else {
      @json.to_json(phase)
    },
  }
}

///|
fn Composer::attributes(
  self : Composer,
  mode : Int32,
  literal : Name,
) -> Array[Json] {
  let attributes : Array[Json] = []
  if mode == 0 {
    return attributes
  }
  // A legacy keyword is adjacent to the specifier across spaces only. Other
  // token gaps independently include CRLF, including gaps after the keyword.
  self.write(" " + (if mode >= 3 { "assert" } else { "with" }))
  self.write(self.gap + "{" + self.gap)
  if mode is (2 | 4) {
    let names = [
      Identifier("t\\u0079pe", "type"),
      Literal("'mode'", @json.to_json("mode")),
    ]
    for index, name in names {
      if index > 0 {
        self.write("," + self.gap)
      }
      let start = self.offset()
      let key = self.name(name)
      self.write(self.gap + ":" + self.gap)
      let value = self.name(literal)
      attributes.push({
        "type": "ImportAttribute",
        "start": start,
        "end": self.offset(),
        "key": key,
        "value": value,
      })
    }
    self.write(",")
  }
  self.write(self.gap + "}")
  attributes
}

///|
fn Composer::arrow(
  self : Composer,
  phase : String,
  name : Name,
  literal : Name,
  mode : Int32,
  flavor : Int32,
) -> Json {
  let start = self.offset()
  self.write("(")
  let parameter = self.name(name)
  self.write(")=>" + self.gap)
  let body = self.call(phase, literal, mode, flavor)
  {
    "type": "ArrowFunctionExpression",
    "start": start,
    "end": self.offset(),
    "id": null,
    "generator": false,
    "async": false,
    "params": [parameter],
    "body": body,
    "expression": true,
  }
}
