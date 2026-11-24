///|
/// One independently composed complete export source and expected AST.
pub struct Case {
  source : Bytes
  expected : Json
  family : Int32
  attributes_present : Bool
}

///|
priv enum Name {
  Identifier(String, String)
  Literal(String, Json)
}

///|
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
fn Composer::number(self : Composer, raw : String, value : Int32) -> Json {
  let start = self.offset()
  self.write(raw)
  {
    "type": "Literal",
    "start": start,
    "end": self.offset(),
    "value": value,
    "raw": raw,
  }
}

///|
fn Composer::specifier(
  self : Composer,
  origin : Name,
  exported : Name,
  aliased : Bool,
) -> Json {
  let start = self.offset()
  let origin = self.name(origin)
  let exported = if aliased {
    self.write(self.gap + "as" + self.gap)
    self.name(exported)
  } else {
    origin
  }
  {
    "type": "ExportSpecifier",
    "start": start,
    "end": self.offset(),
    "local": origin,
    "exported": exported,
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
fn Composer::attributes(
  self : Composer,
  mode : Int32,
  seed : UInt64,
) -> Array[Json] {
  let attributes : Array[Json] = []
  if mode == 0 {
    return attributes
  }
  self.write(self.gap + "with" + self.gap + "{" + self.gap)
  if mode == 2 {
    attributes.push(
      self.attribute(
        Identifier("type", "type"),
        Literal("\"json\"", @json.to_json("json")),
      ),
    )
  } else if mode == 3 {
    attributes.push(
      self.attribute(
        Literal("\"t\\u0079pe\"", @json.to_json("type")),
        Literal("\"json\"", @json.to_json("json")),
      ),
    )
    self.write("," + self.gap)
    attributes.push(
      self.attribute(
        Identifier("𝒜", "𝒜"),
        Literal("\"\\uD800\"", ({ "utf16": [55296] } : Json)),
      ),
    )
  } else if mode == 4 {
    attributes.push(
      self.attribute(
        Literal("\"\\uD800\"", ({ "utf16": [55296] } : Json)),
        Literal("\"\\0\"", ({ "utf16": [0] } : Json)),
      ),
    )
    self.write("," + self.gap)
    attributes.push(
      self.attribute(
        Literal("\"\"", @json.to_json("")),
        Literal("\"\\uDFFF\"", ({ "utf16": [57343] } : Json)),
      ),
    )
  }
  if !attributes.is_empty() && (seed & 4UL) != 0UL {
    self.write(",")
  }
  self.write(self.gap + "}")
  attributes
}

///|
fn Composer::variable(self : Composer, kind : String, seed : UInt64) -> Json {
  let start = self.offset()
  self.write(kind + self.gap)
  let first = self.offset()
  let name = self.name(
    if (seed & 1UL) == 0UL {
      Identifier("local", "local")
    } else {
      Identifier("l\\u006fcal", "local")
    },
  )
  self.write("=" + self.gap)
  let value = self.number("1", 1)
  let declarator : Json = {
    "type": "VariableDeclarator",
    "start": first,
    "end": self.offset(),
    "id": name,
    "init": value,
  }
  self.write(";")
  {
    "type": "VariableDeclaration",
    "start": start,
    "end": self.offset(),
    "kind": kind,
    "declarations": [declarator],
  }
}

///|
fn Composer::function(
  self : Composer,
  default_export : Bool,
  seed : UInt64,
) -> Json {
  let start = self.offset()
  let is_async = (seed & 2UL) != 0UL
  let generator = (seed & 4UL) != 0UL
  if is_async {
    self.write("async ")
  }
  self.write("function")
  if generator {
    self.write("*")
  }
  self.write(self.gap)
  let name : Json = if !default_export || (seed & 1UL) != 0UL {
    self.name(Identifier("f", "f"))
  } else {
    Json::null()
  }
  self.write("(" + self.gap)
  let parameter = self.name(Identifier("a", "a"))
  self.write(self.gap + ")" + self.gap)
  let body_start = self.offset()
  self.write("{" + self.gap)
  let return_start = self.offset()
  self.write("return ")
  let argument = self.name(Identifier("a", "a"))
  self.write(";")
  let returned : Json = {
    "type": "ReturnStatement",
    "start": return_start,
    "end": self.offset(),
    "argument": argument,
  }
  self.write(self.gap + "}")
  let body : Json = {
    "type": "BlockStatement",
    "start": body_start,
    "end": self.offset(),
    "body": [returned],
  }
  {
    "type": "FunctionDeclaration",
    "start": start,
    "end": self.offset(),
    "id": name,
    "generator": generator,
    "async": is_async,
    "params": [parameter],
    "body": body,
    "expression": false,
  }
}

///|
fn Composer::class_node(
  self : Composer,
  default_export : Bool,
  seed : UInt64,
) -> Json {
  let start = self.offset()
  self.write("class" + self.gap)
  let name : Json = if !default_export || (seed & 1UL) != 0UL {
    self.name(Identifier("C", "C"))
  } else {
    Json::null()
  }
  let heritage : Json = if (seed & 2UL) != 0UL {
    self.write(self.gap + "extends" + self.gap)
    self.name(Identifier("Base", "Base"))
  } else {
    Json::null()
  }
  self.write(self.gap)
  let body_start = self.offset()
  self.write("{" + self.gap + "}")
  let body : Json = {
    "type": "ClassBody",
    "start": body_start,
    "end": self.offset(),
    "body": [],
  }
  {
    "type": "ClassDeclaration",
    "start": start,
    "end": self.offset(),
    "decorators": [],
    "id": name,
    "superClass": heritage,
    "body": body,
  }
}

///|
fn compose(
  family : Int32,
  name : Name,
  source : Name,
  mode : Int32,
  gap : String,
  semicolon : Bool,
  seed : UInt64,
) -> Case {
  let output = Composer::{ bytes: @buffer.Buffer(), gap, }
  let body : Array[Json] = []
  if family is (5 | 6) {
    body.push(output.variable("const", seed))
    output.write(gap)
  }
  let start = output.offset()
  output.write("export" + gap)
  let exported : Json = if family <= 6 || family == 13 {
    let specifiers : Array[Json] = []
    let mut exported : Json = Json::null()
    if family is (2 | 3) {
      output.write("*")
      if family == 2 {
        output.write(gap + "as" + gap)
        exported = output.name(name)
      }
    } else {
      output.write("{" + gap)
      if family is (0 | 1) {
        specifiers.push(
          output.specifier(name, Identifier("alias", "alias"), family == 1),
        )
        if family == 1 {
          output.write("," + gap)
          specifiers.push(
            output.specifier(Identifier("default", "default"), name, true),
          )
        }
      } else if family is (5 | 6) {
        let origin = if (seed & 1UL) == 0UL {
          Identifier("local", "local")
        } else {
          Identifier("l\\u006fcal", "local")
        }
        specifiers.push(output.specifier(origin, name, family == 5))
      }
      if !specifiers.is_empty() && (seed & 8UL) != 0UL {
        output.write(",")
      }
      output.write(gap + "}")
    }
    let module_source : Json = if family <= 4 {
      output.write(gap + "from" + gap)
      output.name(source)
    } else {
      Json::null()
    }
    let attributes = if family <= 4 {
      output.attributes(mode, seed)
    } else {
      []
    }
    if semicolon {
      output.write(";")
    }
    if family is (2 | 3) {
      {
        "type": "ExportAllDeclaration",
        "start": start,
        "end": output.offset(),
        "exported": exported,
        "source": module_source,
        "attributes": attributes,
      }
    } else {
      {
        "type": "ExportNamedDeclaration",
        "start": start,
        "end": output.offset(),
        "declaration": null,
        "specifiers": specifiers,
        "source": module_source,
        "attributes": attributes,
      }
    }
  } else if family == 7 {
    output.write("default" + gap)
    let child = output.number("16", 16)
    if semicolon {
      output.write(";")
    }
    {
      "type": "ExportDefaultDeclaration",
      "start": start,
      "end": output.offset(),
      "declaration": child,
    }
  } else if family == 8 {
    let child = output.variable(
      if (seed & 2UL) == 0UL {
        "let"
      } else {
        "var"
      },
      seed,
    )
    {
      "type": "ExportNamedDeclaration",
      "start": start,
      "end": output.offset(),
      "declaration": child,
      "specifiers": [],
      "source": null,
      "attributes": [],
    }
  } else {
    let default_export = family is (9 | 10)
    if default_export {
      output.write("default" + gap)
    }
    let child = if family is (9 | 11) {
      output.function(default_export, seed)
    } else {
      output.class_node(default_export, seed)
    }
    if default_export {
      {
        "type": "ExportDefaultDeclaration",
        "start": start,
        "end": output.offset(),
        "declaration": child,
      }
    } else {
      {
        "type": "ExportNamedDeclaration",
        "start": start,
        "end": output.offset(),
        "declaration": child,
        "specifiers": [],
        "source": null,
        "attributes": [],
      }
    }
  }
  body.push(exported)
  output.write("\n")
  let expected : Json = {
    "program": {
      "type": "Program",
      "start": 0,
      "end": output.offset(),
      "sourceType": "module",
      "hashbang": null,
      "body": body,
    },
    "comments": [],
    "diagnostics": [],
  }
  {
    source: output.bytes.to_bytes(),
    expected,
    family,
    attributes_present: family <= 4 && mode != 0,
  }
}

///|
/// Compose 1924 complete byte-span references without parser/builder dependencies.
pub fn generate(seed : UInt64) -> Array[Case] raise {
  let names = [
    Identifier("a", "a"),
    Identifier("\\u0061", "a"),
    Identifier("class", "class"),
    Identifier("𝒜", "𝒜"),
    Literal("\"x-y\"", @json.to_json("x-y")),
    Literal("\"\"", @json.to_json("")),
    Literal("\"\\uD83D\\uDE00\"", @json.to_json("😀")),
  ]
  let sources = [
    Literal("\"./m\"", @json.to_json("./m")),
    Literal("\"\\u006d\"", @json.to_json("m")),
    Literal("\"λ\"", @json.to_json("λ")),
    Literal("\"\\uD800\"", ({ "utf16": [55296] } : Json)),
  ]
  let cases : Array[Case] = []
  for family in [0, 1, 2, 3, 4, 5, 6, 7, 13] {
    let name_count = if family is (0 | 1 | 2 | 5) { names.length() } else { 1 }
    let source_count = if family <= 4 { sources.length() } else { 1 }
    let modes = if family <= 4 { 5 } else { 1 }
    for name_index in 0..<name_count {
      for source_index in 0..<source_count {
        for mode in 0..<modes {
          for gap in [" ", "\r\n"] {
            for semicolon in [false, true] {
              cases.push(
                compose(
                  family,
                  names[name_index],
                  sources[source_index],
                  mode,
                  gap,
                  semicolon,
                  seed + cases.length().to_uint64(),
                ),
              )
            }
          }
        }
      }
    }
  }
  for family in 8..<13 {
    let variants = match family {
      8 | 10 | 11 => 4
      9 => 8
      _ => 2
    }
    for variant in 0..<variants {
      let flags = match family {
        11 => variant.to_uint64() * 2UL
        12 => variant.to_uint64() * 2UL
        _ => variant.to_uint64()
      }
      for gap in [" ", "\r\n"] {
        cases.push(compose(family, names[0], sources[0], 0, gap, true, flags))
      }
    }
  }
  assert_eq(cases.length(), 1924)
  cases
}
