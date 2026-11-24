///|
fn Composer::mixed_statement(
  self : Composer,
  expression : Json,
  start : Int32,
) -> Json {
  self.write(";")
  {
    "type": "ExpressionStatement",
    "start": start,
    "end": self.offset(),
    "expression": expression,
  }
}

///|
fn Composer::mixed_suspension(self : Composer, kind : String) -> Json {
  let start = self.offset()
  self.write(if kind == "AwaitExpression" { "await " } else { "yield " })
  let argument = self.call("", Identifier("a", "a"), 0, 0)
  if kind == "AwaitExpression" {
    { "type": kind, "start": start, "end": self.offset(), "argument": argument }
  } else {
    {
      "type": kind,
      "start": start,
      "end": self.offset(),
      "argument": argument,
      "delegate": false,
    }
  }
}

///|
fn Composer::mixed_arrow_meta(self : Composer) -> Json {
  let start = self.offset()
  self.write("()=>")
  let body = self.meta(true)
  {
    "type": "ArrowFunctionExpression",
    "start": start,
    "end": self.offset(),
    "id": null,
    "async": false,
    "generator": false,
    "expression": true,
    "params": [],
    "body": body,
  }
}

///|
fn Composer::mixed_super_import(self : Composer) -> Json {
  let start = self.offset()
  self.write("import(")
  let member_start = self.offset()
  self.write("super")
  let object : Json = {
    "type": "Super",
    "start": member_start,
    "end": self.offset(),
  }
  self.write(".")
  let property = self.name(Identifier("value", "value"))
  let source : Json = {
    "type": "MemberExpression",
    "start": member_start,
    "end": self.offset(),
    "object": object,
    "property": property,
    "computed": false,
    "optional": false,
  }
  self.write(")")
  {
    "type": "ImportExpression",
    "start": start,
    "end": self.offset(),
    "source": source,
    "options": null,
    "phase": null,
  }
}

///|
fn island_case(output : Composer, node : Json) -> Case {
  output.write("\n")
  {
    family: -1,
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
    module_only: false,
    supported_tc39: true,
    attribute_syntax: "absent",
  }
}

///|
fn suspension_island(gap : String, asynchronous : Bool) -> Case {
  let output : Composer = { bytes: @buffer.Buffer(), gap, }
  let start = output.offset()
  output.write(if asynchronous { "async function " } else { "function* " })
  let id = output.name(
    Identifier(
      if asynchronous {
        "island_async"
      } else {
        "island_gen"
      },
      if asynchronous {
        "island_async"
      } else {
        "island_gen"
      },
    ),
  )
  output.write("(")
  let parameter = output.name(Identifier("a", "a"))
  output.write(")" + gap)
  let block_start = output.offset()
  output.write("{" + gap)
  let statement_start = output.offset()
  let expression = output.mixed_suspension(
    if asynchronous {
      "AwaitExpression"
    } else {
      "YieldExpression"
    },
  )
  let statement = output.mixed_statement(expression, statement_start)
  output.write(gap)
  let return_start = output.offset()
  output.write("return ")
  let arrow = output.mixed_arrow_meta()
  output.write(";")
  let returned : Json = {
    "type": "ReturnStatement",
    "start": return_start,
    "end": output.offset(),
    "argument": arrow,
  }
  output.write(gap + "}")
  let body : Json = {
    "type": "BlockStatement",
    "start": block_start,
    "end": output.offset(),
    "body": [statement, returned],
  }
  let node : Json = {
    "type": "FunctionDeclaration",
    "start": start,
    "end": output.offset(),
    "id": id,
    "async": asynchronous,
    "generator": !asynchronous,
    "expression": false,
    "params": [parameter],
    "body": body,
  }
  island_case(output, node)
}

///|
fn class_island(gap : String) -> Case {
  let output : Composer = { bytes: @buffer.Buffer(), gap, }
  let start = output.offset()
  output.write("class ")
  let id = output.name(Identifier("ScopeIsland", "ScopeIsland"))
  output.write(" extends ")
  let heritage = output.name(Identifier("Base", "Base"))
  output.write(gap)
  let body_start = output.offset()
  output.write("{" + gap)
  let field_start = output.offset()
  let key = output.name(Identifier("field", "field"))
  output.write("=")
  let value = output.mixed_arrow_meta()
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
  output.write(gap)
  let static_start = output.offset()
  output.write("static" + gap + "{" + gap)
  let statement_start = output.offset()
  let expression = output.meta(false)
  let statement = output.mixed_statement(expression, statement_start)
  output.write(gap + "}")
  let static_node : Json = {
    "type": "StaticBlock",
    "start": static_start,
    "end": output.offset(),
    "body": [statement],
  }
  output.write(gap)
  let method_start = output.offset()
  let key = output.name(Identifier("method", "method"))
  let function_start = output.offset()
  output.write("()" + gap)
  let block_start = output.offset()
  output.write("{" + gap)
  let return_start = output.offset()
  output.write("return ")
  let arrow_start = output.offset()
  output.write("()=>")
  let body = output.mixed_super_import()
  let arrow : Json = {
    "type": "ArrowFunctionExpression",
    "start": arrow_start,
    "end": output.offset(),
    "id": null,
    "async": false,
    "generator": false,
    "expression": true,
    "params": [],
    "body": body,
  }
  output.write(";")
  let returned : Json = {
    "type": "ReturnStatement",
    "start": return_start,
    "end": output.offset(),
    "argument": arrow,
  }
  output.write(gap + "}")
  let block : Json = {
    "type": "BlockStatement",
    "start": block_start,
    "end": output.offset(),
    "body": [returned],
  }
  let function_node : Json = {
    "type": "FunctionExpression",
    "start": function_start,
    "end": output.offset(),
    "id": null,
    "async": false,
    "generator": false,
    "expression": false,
    "params": [],
    "body": block,
  }
  let method_node : Json = {
    "type": "MethodDefinition",
    "start": method_start,
    "end": output.offset(),
    "decorators": [],
    "key": key,
    "value": function_node,
    "computed": false,
    "static": false,
    "kind": "method",
  }
  output.write(gap + "}")
  let body : Json = {
    "type": "ClassBody",
    "start": body_start,
    "end": output.offset(),
    "body": [field, static_node, method_node],
  }
  let node : Json = {
    "type": "ClassDeclaration",
    "start": start,
    "end": output.offset(),
    "decorators": [],
    "id": id,
    "superClass": heritage,
    "body": body,
  }
  island_case(output, node)
}

///|
fn mixed_islands(gap : String) -> Array[(String, Case)] {
  [
    ("async-island", suspension_island(gap, true)),
    ("generator-island", suspension_island(gap, false)),
    ("super-static-field-island", class_island(gap)),
  ]
}
