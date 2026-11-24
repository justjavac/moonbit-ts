///|
fn compose(
  family : Int32,
  name : Name,
  literal : Name,
  mode : Int32,
  gap : String,
  class_name~ : String = "C",
  dynamic_phase~ : String = "source",
) -> Case {
  let output : Composer = { bytes: @buffer.Buffer(), gap, }
  let start = output.offset()
  let attribute_syntax = if family <= 5 {
    match mode {
      0 => "absent"
      1 | 2 => "with"
      _ => "assert"
    }
  } else {
    "absent"
  }
  let node : Json = if family <= 3 {
    output.write("import" + gap)
    if family is (1 | 2) {
      output.write(if family == 1 { "source" + gap } else { "defer" + gap })
    }
    let specifiers : Array[Json] = []
    if family != 3 {
      let first = output.offset()
      if family == 2 {
        output.write("*" + gap + "as" + gap)
      }
      let binding = output.name(name)
      specifiers.push({
        "type": if family == 2 {
          "ImportNamespaceSpecifier"
        } else {
          "ImportDefaultSpecifier"
        },
        "start": first,
        "end": output.offset(),
        "local": binding,
      })
      output.write(gap + "from" + gap)
    }
    let source = output.name(literal)
    let attributes = output.attributes(mode, literal)
    output.write(";")
    {
      "type": "ImportDeclaration",
      "start": start,
      "end": output.offset(),
      "specifiers": specifiers,
      "source": source,
      "attributes": attributes,
      "phase": if family == 1 {
        @json.to_json("source")
      } else if family == 2 {
        @json.to_json("defer")
      } else {
        @json.null
      },
    }
  } else if family <= 5 {
    output.write("export" + gap)
    let specifiers : Array[Json] = []
    if family == 4 {
      output.write("*" + gap + "from" + gap)
    } else {
      output.write("{" + gap)
      let first = output.offset()
      let origin = output.name(name)
      output.write(gap + "as" + gap)
      let exported = output.name(Identifier("alias", "alias"))
      specifiers.push({
        "type": "ExportSpecifier",
        "start": first,
        "end": output.offset(),
        "local": origin,
        "exported": exported,
      })
      output.write(gap + "}" + gap + "from" + gap)
    }
    let source = output.name(literal)
    let attributes = output.attributes(mode, literal)
    output.write(";")
    if family == 4 {
      {
        "type": "ExportAllDeclaration",
        "start": start,
        "end": output.offset(),
        "exported": null,
        "source": source,
        "attributes": attributes,
      }
    } else {
      {
        "type": "ExportNamedDeclaration",
        "start": start,
        "end": output.offset(),
        "declaration": null,
        "specifiers": specifiers,
        "source": source,
        "attributes": attributes,
      }
    }
  } else if family is (10 | 11 | 13) {
    output.write("function" + gap)
    let identifier = output.name(name)
    output.write("()" + gap)
    let opening = output.offset()
    output.write("{" + gap)
    let return_start = output.offset()
    output.write("return ")
    let argument = if family == 10 {
      output.meta(false)
    } else if family == 11 {
      output.call(dynamic_phase, literal, mode, 0)
    } else {
      output.arrow("defer", name, literal, mode, 3)
    }
    output.write(";")
    let statement : Json = {
      "type": "ReturnStatement",
      "start": return_start,
      "end": output.offset(),
      "argument": argument,
    }
    output.write(gap + "}")
    let body : Json = {
      "type": "BlockStatement",
      "start": opening,
      "end": output.offset(),
      "body": [statement],
    }
    {
      "type": "FunctionDeclaration",
      "start": start,
      "end": output.offset(),
      "id": identifier,
      "generator": false,
      "async": false,
      "params": [],
      "body": body,
      "expression": false,
    }
  } else if family == 14 {
    output.write("class" + gap)
    let identifier = output.name(Identifier(class_name, class_name))
    output.write(gap)
    let opening = output.offset()
    output.write("{" + gap)
    let field_start = output.offset()
    let key = output.name(name)
    output.write(gap + "=" + gap)
    let value = output.call(dynamic_phase, literal, mode, 2)
    output.write(";")
    let field : Json = {
      "type": "PropertyDefinition",
      "start": field_start,
      "end": output.offset(),
      "decorators": [],
      "key": key,
      "value": value,
      "computed": false,
      "static": false,
    }
    output.write(gap + "}")
    let body : Json = {
      "type": "ClassBody",
      "start": opening,
      "end": output.offset(),
      "body": [field],
    }
    {
      "type": "ClassDeclaration",
      "start": start,
      "end": output.offset(),
      "decorators": [],
      "id": identifier,
      "superClass": null,
      "body": body,
    }
  } else if family == 15 {
    output.write("for" + gap + "(" + gap)
    let init = output.call(dynamic_phase, literal, mode, 1)
    output.write(";" + gap + ";" + gap + ")" + gap)
    let opening = output.offset()
    output.write("{" + gap + "}")
    let body : Json = {
      "type": "BlockStatement",
      "start": opening,
      "end": output.offset(),
      "body": [],
    }
    {
      "type": "ForStatement",
      "start": start,
      "end": output.offset(),
      "init": init,
      "test": null,
      "update": null,
      "body": body,
    }
  } else {
    let expression = match family {
      6 => output.call("", literal, mode, 0)
      7 => output.call("source", literal, mode, 0)
      8 => output.call("defer", literal, mode, 0)
      9 => output.meta(false)
      _ => output.arrow(dynamic_phase, name, literal, mode, 0)
    }
    output.write(";")
    {
      "type": "ExpressionStatement",
      "start": start,
      "end": output.offset(),
      "expression": expression,
    }
  }
  output.write("\n")
  {
    family,
    source: output.bytes.to_bytes(),
    expected: {
      "program": {
        "type": "Program",
        "start": 0,
        "end": output.offset(),
        "sourceType": "module",
        "hashbang": null,
        "body": [node],
      },
      "comments": [],
      "diagnostics": [],
    },
    module_only: family <= 5 || family is (9 | 10 | 13),
    supported_tc39: !(family is (1 | 7 | 11 | 12 | 14 | 15) && mode != 0),
    attribute_syntax,
  }
}

///|
/// Generate 4000 independent grammar combinations, with Unicode and complete frames.
pub fn generate() -> Array[Case] {
  let names = [
    Identifier("data", "data"),
    Identifier("from", "from"),
    Identifier("source", "source"),
    Identifier("d\\u0061ta", "data"),
    Identifier("𝒜", "𝒜"),
  ]
  let literals = [
    Literal("'m'", @json.to_json("m")),
    Literal("'\\u006d'", @json.to_json("m")),
    Literal("'λ'", @json.to_json("λ")),
    Literal("'😀'", @json.to_json("😀")),
    Literal("'\\uD800'", ({ "utf16": [55296] } : Json)),
  ]
  let cases : Array[Case] = []
  for family in 0..<16 {
    for name in names {
      for literal in literals {
        for mode in 0..<5 {
          for gap in [" ", "\r\n"] {
            cases.push(compose(family, name, literal, mode, gap))
          }
        }
      }
    }
  }
  cases
}
