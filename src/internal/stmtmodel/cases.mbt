///|
/// Independent generated syntax and raw-comment expectations, not a parser tree.
pub struct Case {
  name : String
  source : Bytes
  expected : Json
  source_type : @parser.SourceType
  preserve_parens : Bool
  resource_management : @parser.ResourceManagement
}

///|
fn comment_expectations(source : Bytes) -> Array[Json] {
  let values : Array[Json] = []
  for index = 0; index < source.length(); {
    let tail = source[index:]
    let (size, body) = if tail.has_prefix(b"/*gap*/") {
      (7, "gap")
    } else if tail.has_prefix(b"/*\n*/") {
      (5, "\n")
    } else {
      continue index + 1
    }
    values.push({
      "type": "Block",
      "start": index,
      "end": index + size,
      "value": body,
    })
    continue index + size
  }
  values
}

///|
fn finish_case(
  name : String,
  statements : ArrayView[Fragment],
  goal : @parser.SourceType,
  preserve : Bool,
  gap : String,
  resource_management~ : @parser.ResourceManagement = Disabled,
) -> Case {
  let text = StringBuilder()
  let body : Array[Json] = []
  for statement in statements {
    body.push(relocate(statement.node, byte_length(text.to_string())))
    text.write_string(statement.text + gap)
  }
  let source = @utf8.encode(text.to_string())
  let expected : Json = {
    "program": {
      "type": "Program",
      "start": 0,
      "end": source.length(),
      "sourceType": if goal == Module {
        "module"
      } else {
        "script"
      },
      "hashbang": @json.null,
      "body": body,
    },
    "comments": comment_expectations(source),
    "diagnostics": [],
  }
  {
    name,
    source,
    expected,
    source_type: goal,
    preserve_parens: preserve,
    resource_management,
  }
}

///|
/// Generate bounded statement templates with source offsets from UTF-8 lengths.
///
/// This model imports no parser implementation or AST builder. It expresses the
/// specification productions directly and uses the parser package only for the
/// source-goal value stored in each case.
pub fn generate(
  seed : UInt64,
  source_type~ : @parser.SourceType,
  preserve_parens~ : Bool,
) -> Array[Case] {
  let suffix = ((seed * 6364136223846793005UL + 1442695040888963407UL) >> 32).to_string()
  let name = identifier("v" + suffix)
  let argument = identifier("arg" + suffix)
  let condition = identifier("ready" + suffix)
  let iterable = identifier("items" + suffix)
  let label = identifier("L" + suffix)
  let value = number((seed & 15UL).to_int() + 1)
  let result : Array[Case] = []
  for variant, gap in [" ", "\n", "\r\n", "/*gap*/", "/*\n*/", "\u{2028}"] {
    let statements : Array[(String, Array[Fragment])] = []
    let leaf = expression_statement(name)
    let empty = empty_statement()
    let debug = debugger_statement()
    let body = block([leaf, debug], gap)
    let loop_body = block(
      [jump("ContinueStatement", None), jump("BreakStatement", None)],
      gap,
    )
    statements.push(("empty", [empty]))
    statements.push(("expression", [leaf]))
    statements.push(("var", [declaration("var", name, None, gap)]))
    statements.push(("let", [declaration("let", name, Some(value), gap)]))
    statements.push(("const", [declaration("const", name, Some(value), gap)]))
    statements.push(("block", [body]))
    statements.push(("if", [if_statement(condition, leaf, None, gap)]))
    statements.push(
      ("if-else", [if_statement(condition, body, Some(debug), gap)]),
    )
    let inner = if_statement(argument, leaf, Some(debug), gap)
    statements.push(
      ("nearest-else", [if_statement(condition, inner, None, gap)]),
    )
    statements.push(
      (
        "while",
        [condition_body("WhileStatement", "while", condition, loop_body, gap)],
      ),
    )
    statements.push(("do", [do_statement(loop_body, condition, gap)]))
    statements.push(
      (
        "do-ASI-same-line",
        [do_statement(empty, condition, gap, semicolon=false), debug],
      ),
    )
    for mask in 0..<8 {
      statements.push(
        (
          "classic-for-\{mask}",
          [
            classic_for(
              if (mask & 1) != 0 {
                Some(infix(name, "=", value, gap))
              } else {
                None
              },
              if (mask & 2) != 0 {
                Some(condition)
              } else {
                None
              },
              if (mask & 4) != 0 {
                Some(infix(name, "=", argument, gap))
              } else {
                None
              },
              loop_body,
              gap,
            ),
          ],
        ),
      )
    }
    statements.push(
      (
        "for-in-reference",
        [
          for_in_of(
            name,
            sequence(iterable, argument, gap),
            loop_body,
            of=false,
            gap,
          ),
        ],
      ),
    )
    statements.push(
      (
        "for-in-var",
        [
          for_in_of(
            declaration("var", name, None, gap, semicolon=false),
            iterable,
            empty,
            of=false,
            gap,
          ),
        ],
      ),
    )
    statements.push(
      (
        "for-of-const",
        [
          for_in_of(
            declaration("const", name, None, gap, semicolon=false),
            iterable,
            loop_body,
            of=true,
            gap,
          ),
        ],
      ),
    )
    let island = grouped(infix(argument, "in", iterable, gap), preserve_parens)
    statements.push(
      (
        "NoIn-group",
        [
          classic_for(
            Some(infix(name, "=", island, gap)),
            None,
            None,
            empty,
            gap,
          ),
        ],
      ),
    )
    let ternary = conditional(
      condition,
      infix(argument, "in", iterable, gap),
      value,
      gap,
    )
    statements.push(
      (
        "NoIn-consequent",
        [
          classic_for(
            Some(infix(name, "=", ternary, gap)),
            None,
            None,
            empty,
            gap,
          ),
        ],
      ),
    )
    statements.push(
      (
        "NoIn-call-island",
        [
          classic_for(
            Some(call(name, infix(argument, "in", iterable, gap))),
            None,
            None,
            empty,
            gap,
          ),
        ],
      ),
    )
    let case_zero = switch_case(
      Some(value),
      [leaf, jump("BreakStatement", None)],
      gap,
    )
    let case_default = switch_case(None, [debug], gap)
    let case_last = switch_case(Some(number(42)), [], gap)
    statements.push(
      (
        "switch",
        [switch_statement(name, [case_zero, case_default, case_last], gap)],
      ),
    )
    let thrown = throw_statement(argument)
    let handler = catch_clause(Some(argument), block([thrown], gap), gap)
    let optional = catch_clause(None, body, gap)
    statements.push(
      ("try-catch", [try_statement(body, Some(handler), None, gap)]),
    )
    statements.push(
      ("try-optional-catch", [try_statement(body, Some(optional), None, gap)]),
    )
    statements.push(
      ("try-finally", [try_statement(body, None, Some(body), gap)]),
    )
    statements.push(
      (
        "try-catch-finally",
        [try_statement(body, Some(handler), Some(body), gap)],
      ),
    )
    statements.push(("throw", [thrown]))
    statements.push(
      (
        "label-block-break",
        [labeled(label, block([jump("BreakStatement", Some(label))], gap), gap)],
      ),
    )
    let labelled_loop = condition_body(
      "WhileStatement",
      "while",
      condition,
      block(
        [
          jump("ContinueStatement", Some(label)),
          jump("BreakStatement", Some(label)),
        ],
        gap,
      ),
      gap,
    )
    statements.push(("label-loop", [labeled(label, labelled_loop, gap)]))
    let fn_body = block([return_statement(Some(argument))], gap)
    let function = function_declaration(name, argument, fn_body, gap)
    statements.push(("function-return", [function]))
    let strict = expression_statement(
      string_literal("'use strict'", "use strict"),
    )
    statements.push(
      (
        "function-directive",
        [
          function_declaration(
            name,
            argument,
            block([strict, return_statement(Some(argument))], gap),
            gap,
          ),
        ],
      ),
    )
    let escaped = expression_statement(
      string_literal("'use\\x20strict'", "use strict"),
    )
    statements.push(("escaped-directive", [escaped, leaf]))
    let grouped_string = expression_statement(
      grouped(string_literal("'use strict'", "use strict"), preserve_parens),
    )
    statements.push(("grouped-non-directive", [grouped_string, leaf]))
    statements.push(("debugger", [debug]))
    statements.push(
      (
        "ASI-expressions",
        [
          expression_statement(name, semicolon=false),
          expression_statement(argument, semicolon=false),
        ],
      ),
    )
    statements.push(
      (
        "escaped-identifier",
        [
          expression_statement(
            identifier("\\u0076" + suffix, name="v" + suffix),
          ),
        ],
      ),
    )
    if source_type != Module {
      statements.push(("with", [with_statement(name, body, gap)]))
      statements.push(
        ("Annex-B-if-function", [if_statement(condition, function, None, gap)]),
      )
      statements.push(
        ("Annex-B-label-function", [labeled(label, function, gap)]),
      )
      statements.push(
        (
          "Annex-B-for-in-initializer",
          [
            for_in_of(
              declaration("var", name, Some(value), gap, semicolon=false),
              iterable,
              empty,
              of=false,
              gap,
            ),
          ],
        ),
      )
    }
    if source_type == CommonJs {
      statements.push(("CommonJs-return", [return_statement(Some(argument))]))
    }
    for (family, items) in statements {
      let case_gap = if family == "ASI-expressions" {
        "\n"
      } else if family == "do-ASI-same-line" {
        " "
      } else {
        gap
      }
      result.push(
        finish_case(
          "seed=\{seed}/gap=\{variant}/\{family}",
          items[:],
          source_type,
          preserve_parens,
          case_gap,
        ),
      )
    }
  }
  result
}

///|
/// Apply only the requested comment-table policy to the independent expectation.
pub fn Case::snapshot(self : Case, comments~ : Bool = true) -> Json {
  if comments {
    return self.expected
  }
  guard self.expected is Object(fields) else {
    abort("model root must be an object")
  }
  let result : Map[String, Json] = Map([])
  for key, value in fields {
    result[key] = if key == "comments" { Json::array([]) } else { value }
  }
  Json::object(result)
}
