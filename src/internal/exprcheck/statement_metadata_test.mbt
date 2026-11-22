///|
fn metadata_reference(comment : Json, extra_field~ : Bool = false) -> Json {
  let block : Json = if extra_field {
    {
      "type": "BlockStatement",
      "start": 11,
      "end": 18,
      "body": [],
      "comments": [comment],
      "unknown": true,
    }
  } else {
    {
      "type": "BlockStatement",
      "start": 11,
      "end": 18,
      "body": [],
      "comments": [comment],
    }
  }
  {
    "program": {
      "type": "Program",
      "start": 0,
      "end": 18,
      "sourceType": "script",
      "hashbang": @json.null,
      "body": [
        {
          "type": "IfStatement",
          "start": 0,
          "end": 18,
          "test": { "type": "Identifier", "start": 3, "end": 4, "name": "x" },
          "consequent": {
            "type": "ExpressionStatement",
            "start": 5,
            "end": 7,
            "expression": {
              "type": "Identifier",
              "start": 5,
              "end": 6,
              "name": "y",
            },
          },
          "alternate": block,
        },
      ],
    },
    "comments": [comment],
    "diagnostics": [],
  }
}

///|
test "statement oracle checks attachment position sameLine raw bytes and unknown fields" {
  let source = @source.SourceText(
    b"if(x)y;else{/*x*/}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript, source_type=Script)
  let valid : Json = {
    "type": "Block",
    "value": "x",
    "start": 12,
    "end": 17,
    "position": "inside",
    "sameLine": false,
  }
  @exprcheck.verify_statement_snapshot(result, metadata_reference(valid))
  let bad : Array[Json] = [
    {
      "type": "Block",
      "value": "x",
      "start": 12,
      "end": 17,
      "position": "inside",
      "sameLine": true,
    },
    {
      "type": "Block",
      "value": "x",
      "start": 12,
      "end": 17,
      "position": "before",
      "sameLine": false,
    },
    {
      "type": "Block",
      "value": "wrong",
      "start": 12,
      "end": 17,
      "position": "inside",
      "sameLine": false,
    },
    {
      "type": "Block",
      "value": "x",
      "start": 12,
      "end": 17,
      "position": "inside",
      "sameLine": false,
      "unknown": 1,
    },
    {
      "type": "Block",
      "value": "x",
      "start": 12,
      "end": 17,
      "position": "inside",
    },
  ]
  for comment in bad {
    try
      @exprcheck.verify_statement_snapshot(result, metadata_reference(comment))
    catch {
      _ => ()
    } noraise {
      _ => fail("invalid reference metadata was silently accepted")
    }
  }
  try
    @exprcheck.verify_statement_snapshot(
      result,
      metadata_reference(valid, extra_field=true),
    )
  catch {
    _ => ()
  } noraise {
    _ => fail("unknown grammar field was silently accepted")
  }
  result.tree.validate()
}

///|
test "raw-only comments and fully placed comments are distinct reference contracts" {
  let source = @source.SourceText(
    b"// a\nx;",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=JavaScript, source_type=Script)
  let expected : Json = {
    "program": {
      "type": "Program",
      "start": 0,
      "end": 7,
      "sourceType": "script",
      "hashbang": @json.null,
      "body": [
        {
          "type": "ExpressionStatement",
          "start": 5,
          "end": 7,
          "expression": {
            "type": "Identifier",
            "start": 5,
            "end": 6,
            "name": "x",
          },
        },
      ],
    },
    "comments": [{ "type": "Line", "value": " a", "start": 0, "end": 4 }],
    "diagnostics": [],
  }
  @exprcheck.verify_statement_snapshot(result, expected)
  let incomplete : Json = {
    "program": {
      "type": "Program",
      "start": 0,
      "end": 7,
      "sourceType": "script",
      "hashbang": @json.null,
      "body": [
        {
          "type": "ExpressionStatement",
          "start": 5,
          "end": 7,
          "expression": {
            "type": "Identifier",
            "start": 5,
            "end": 6,
            "name": "x",
          },
        },
      ],
    },
    "comments": [
      {
        "type": "Line",
        "value": " a",
        "start": 0,
        "end": 4,
        "position": "before",
      },
    ],
    "diagnostics": [],
  }
  try @exprcheck.verify_statement_snapshot(result, incomplete) catch {
    _ => ()
  } noraise {
    _ => fail("partial placement fields must fail")
  }
}
