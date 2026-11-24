///|
/// One complete independent Module fixture, including native attribute presence.
pub struct Case {
  source : Bytes
  expected : Json
  attributes_present : Bool
}

///|
priv enum Name {
  Identifier(String, String)
  Literal(String, Json)
}

///|
/// The test composer records byte offsets from its own UTF-8 append frontier.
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
    Identifier(raw, decoded) => {
      self.write(raw)
      {
        "type": "Identifier",
        "start": start,
        "end": self.offset(),
        "name": decoded,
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
fn Composer::default_specifier(self : Composer, seed : UInt64) -> Json {
  let start = self.offset()
  let binding = self.name(
    if (seed & 1UL) == 0UL {
      Identifier("data", "data")
    } else {
      Identifier("d\\u0061ta", "data")
    },
  )
  {
    "type": "ImportDefaultSpecifier",
    "start": start,
    "end": self.offset(),
    "local": binding,
  }
}

///|
fn Composer::namespace_specifier(self : Composer, seed : UInt64) -> Json {
  let start = self.offset()
  self.write("*" + self.gap + "as" + self.gap)
  let binding = self.name(
    if (seed & 1UL) == 0UL {
      Identifier("ns", "ns")
    } else {
      Identifier("\\u006eamespace", "namespace")
    },
  )
  {
    "type": "ImportNamespaceSpecifier",
    "start": start,
    "end": self.offset(),
    "local": binding,
  }
}

///|
fn Composer::named_specifier(
  self : Composer,
  name : Name,
  has_alias : Bool,
  second : Bool,
) -> Json {
  let start = self.offset()
  let imported = self.name(name)
  let binding = if has_alias {
    self.write(self.gap + "as" + self.gap)
    self.name(
      if second {
        Identifier("other", "other")
      } else {
        Identifier("l\\u006fcal", "local")
      },
    )
  } else {
    guard imported
      is {
        "name": String(text),
        "start": Number(a, ..),
        "end": Number(b, ..),
        ..
      } else {
      abort("literal import requires alias in model")
    }
    ({ "type": "Identifier", "start": a, "end": b, "name": text } : Json)
  }
  {
    "type": "ImportSpecifier",
    "start": start,
    "end": self.offset(),
    "imported": imported,
    "local": binding,
  }
}

///|
fn Composer::attribute(self : Composer, key : Name, value : Name) -> Json {
  let start = self.offset()
  let key = self.name(key)
  self.write(":" + self.gap)
  let value = self.name(value)
  {
    "type": "ImportAttribute",
    "start": start,
    "end": self.offset(),
    "key": key,
    "value": value,
  }
}

///|
fn compose(
  family : Int32,
  name : Name,
  name_index : Int32,
  source : Name,
  attribute_mode : Int32,
  gap : String,
  semicolon : Bool,
  seed : UInt64,
) -> Case {
  let output = Composer::{ bytes: @buffer.Buffer(), gap, }
  output.write("import" + gap)
  let specifiers : Array[Json] = []
  if family is (1 | 5 | 6 | 8) {
    specifiers.push(output.default_specifier(seed))
    if family is (5 | 6 | 8) {
      output.write("," + gap)
    }
  }
  if family is (2 | 6) {
    specifiers.push(output.namespace_specifier(seed))
  }
  if family is (3 | 4 | 5 | 7 | 8) {
    output.write("{" + gap)
    if family is (3 | 4 | 5) {
      let has_alias = name_index is (2 | 3 | 5) || (seed & 1UL) != 0UL
      specifiers.push(output.named_specifier(name, has_alias, false))
      if family is (4 | 5) {
        output.write("," + gap)
        specifiers.push(
          output.named_specifier(Identifier("b", "b"), true, true),
        )
      }
      if (seed & 2UL) != 0UL {
        output.write(",")
      }
    }
    output.write(gap + "}")
  }
  if family != 0 {
    output.write(gap + "from" + gap)
  }
  let source = output.name(source)
  let attributes : Array[Json] = []
  if attribute_mode != 0 {
    output.write(gap + "with" + gap + "{" + gap)
    if attribute_mode is (2 | 3) {
      attributes.push(
        output.attribute(
          Identifier("type", "type"),
          Literal("\"json\"", @json.to_json("json")),
        ),
      )
      if attribute_mode == 3 {
        output.write("," + gap)
        attributes.push(
          output.attribute(
            Literal("\"mode\"", @json.to_json("mode")),
            Literal("\"strict\"", @json.to_json("strict")),
          ),
        )
      }
    } else if attribute_mode == 4 {
      attributes.push(
        output.attribute(
          Literal("\"t\\u0079pe\"", @json.to_json("type")),
          Literal("\"json\"", @json.to_json("json")),
        ),
      )
      output.write("," + gap)
      attributes.push(
        output.attribute(
          Identifier("𝒜", "𝒜"),
          Literal("\"\\uD800\"", ({ "utf16": [55296] } : Json)),
        ),
      )
    } else if attribute_mode == 5 {
      attributes.push(
        output.attribute(
          Literal("\"\\uD800\"", ({ "utf16": [55296] } : Json)),
          Literal("\"\\0\"", ({ "utf16": [0] } : Json)),
        ),
      )
      output.write("," + gap)
      attributes.push(
        output.attribute(
          Literal("\"\"", @json.to_json("")),
          Literal("\"\\uDFFF\"", ({ "utf16": [57343] } : Json)),
        ),
      )
    }
    if !attributes.is_empty() && (seed & 4UL) != 0UL {
      output.write(",")
    }
    output.write(gap + "}")
  }
  if semicolon {
    output.write(";")
  }
  let end = output.offset()
  output.write("\n")
  let declaration : Json = {
    "type": "ImportDeclaration",
    "start": 0,
    "end": end,
    "specifiers": specifiers,
    "source": source,
    "attributes": attributes,
    "phase": null,
  }
  let expected : Json = {
    "program": {
      "type": "Program",
      "start": 0,
      "end": output.offset(),
      "sourceType": "module",
      "hashbang": null,
      "body": [declaration],
    },
    "comments": [],
    "diagnostics": [],
  }
  {
    source: output.bytes.to_bytes(),
    expected,
    attributes_present: attribute_mode != 0,
  }
}

///|
/// Generate 6480 complete source/AST combinations without using parser or builder.
pub fn generate(seed : UInt64) -> Array[Case] raise {
  let names = [
    Identifier("a", "a"),
    Identifier("\\u0061", "a"),
    Identifier("class", "class"),
    Literal("\"x-y\"", @json.to_json("x-y")),
    Identifier("𝒜", "𝒜"),
    Literal("\"\"", @json.to_json("")),
  ]
  let sources = [
    Literal("\"./m\"", @json.to_json("./m")),
    Literal("\"\\u006d\"", @json.to_json("m")),
    Literal("\"λ\"", @json.to_json("λ")),
    Literal("\"\\uD800\"", ({ "utf16": [55296] } : Json)),
    Literal("\"😀\"", @json.to_json("😀")),
  ]
  let result : Array[Case] = []
  for family in 0..<9 {
    for name_index, name in names {
      for source in sources {
        for attributes in 0..<6 {
          for gap in [" ", "\r\n"] {
            for semicolon in [false, true] {
              result.push(
                compose(
                  family,
                  name,
                  name_index,
                  source,
                  attributes,
                  gap,
                  semicolon,
                  seed + result.length().to_uint64(),
                ),
              )
            }
          }
        }
      }
    }
  }
  assert_eq(result.length(), 6480)
  result
}
