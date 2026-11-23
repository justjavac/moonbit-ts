///|
/// Generate class expectations from grammar-owned source fragments and byte offsets.
pub fn generate_classes(
  seed : UInt64,
  source_type~ : @parser.SourceType,
  preserve_parens~ : Bool,
  resource_management~ : @parser.ResourceManagement = Disabled,
) -> Array[Case] {
  let suffix = ((seed * 6364136223846793005UL + 1442695040888963407UL) >> 32).to_string()
  let name = identifier("C" + suffix)
  let base = identifier("Base" + suffix)
  let parameter = identifier("value" + suffix)
  let value = number((seed & 15UL).to_int() + 1)
  let this_node = fragment("ThisExpression", "this", [])
  let super_node = fragment("Super", "super", [])
  let private_key = private_identifier("#私", "私")
  let private_value = member_access(this_node, private_key)
  let result : Array[Case] = []
  for variant, gap in [" ", "\n", "\r\n", "/*gap*/", "/*\n*/", "\u{2028}"] {
    let templates : Array[(String, Array[Fragment])] = []
    templates.push(
      ("empty-declaration", [class_fragment(Some(name), None, [], gap)]),
    )
    templates.push(
      (
        "empty-expression",
        [
          expression_statement(
            grouped(
              class_fragment(None, None, [], gap, declaration=false),
              preserve_parens,
            ),
          ),
        ],
      ),
    )
    for
      index, heritage in [
        base,
        grouped(
          conditional(identifier("test"), base, identifier("Other"), gap),
          preserve_parens,
        ),
        call(identifier("factory"), value),
      ] {
      templates.push(
        (
          "heritage-\{index}",
          [class_fragment(Some(name), Some(heritage), [], gap)],
        ),
      )
    }
    let keys : Array[(Fragment, Bool)] = [
      (identifier("field" + suffix), false),
      (identifier("async"), false),
      (private_key, false),
      (string_literal("'键'", "键"), false),
      (value, false),
      (grouped(sequence(identifier("key"), value, gap), preserve_parens), true),
    ]
    let initializers : Array[Fragment?] = [
      None,
      Some(value),
      Some(arrow_fragment([], meta_property(), gap)),
    ]
    for key_index, (key, computed) in keys {
      for is_static in [false, true] {
        for value_index, initializer in initializers {
          let element = class_field(
            key,
            initializer,
            gap,
            computed~,
            is_static~,
          )
          for declaration in [false, true] {
            let tree = class_fragment(
              if declaration {
                Some(name)
              } else {
                None
              },
              None,
              [element],
              gap,
              declaration~,
            )
            let statement = if declaration {
              tree
            } else {
              expression_statement(grouped(tree, preserve_parens))
            }
            templates.push(
              (
                "field-\{key_index}-\{is_static}-\{value_index}-\{declaration}",
                [statement],
              ),
            )
          }
        }
      }
    }
    for key_index, (key, computed) in keys {
      for is_static in [false, true] {
        for flavor in 0..<4 {
          let asynchronous = (flavor & 1) != 0
          let generator = (flavor & 2) != 0
          let params : Array[Fragment] = if flavor == 0 {
            [parameter]
          } else if flavor == 1 {
            [default_pattern(parameter, value, gap)]
          } else {
            [array_fragment([Some(parameter)], gap, pattern=true)]
          }
          let statements : Array[Fragment] = []
          if asynchronous {
            statements.push(
              expression_statement(
                suspension(Some(parameter), gap, await_value=true),
              ),
            )
          }
          if generator {
            statements.push(
              expression_statement(
                suspension(Some(value), gap, await_value=false),
              ),
            )
          }
          statements.push(
            return_statement(
              Some(
                arrow_fragment(
                  [],
                  member_access(super_node, identifier("value")),
                  gap,
                ),
              ),
            ),
          )
          let element = class_method(
            key,
            params[:],
            block(statements[:], gap),
            gap,
            computed~,
            is_static~,
            async_function=asynchronous,
            generator~,
          )
          templates.push(
            (
              "method-\{key_index}-\{is_static}-\{flavor}",
              [class_fragment(Some(name), Some(base), [element], gap)],
            ),
          )
        }
        let getter = class_method(
          key,
          [],
          block([return_statement(Some(value))], gap),
          gap,
          kind="get",
          computed~,
          is_static~,
        )
        let setter = class_method(
          key,
          [parameter],
          block(
            [expression_statement(member_access(this_node, parameter))],
            gap,
          ),
          gap,
          kind="set",
          computed~,
          is_static~,
        )
        templates.push(
          (
            "accessors-\{key_index}-\{is_static}",
            [class_fragment(Some(name), None, [getter, setter], gap)],
          ),
        )
      }
    }
    let ordinary_constructor = class_method(
      identifier("constructor"),
      [parameter],
      block(
        [
          expression_statement(
            infix(
              member_access(this_node, identifier("value")),
              "=",
              parameter,
              gap,
            ),
          ),
        ],
        gap,
      ),
      gap,
      kind="constructor",
    )
    templates.push(
      (
        "base-constructor",
        [class_fragment(Some(name), None, [ordinary_constructor], gap)],
      ),
    )
    let derived_constructor = class_method(
      identifier("constructor"),
      [default_pattern(parameter, value, gap)],
      block(
        [
          expression_statement(call(super_node, parameter)),
          return_statement(Some(arrow_fragment([], meta_property(), gap))),
        ],
        gap,
      ),
      gap,
      kind="constructor",
    )
    templates.push(
      (
        "derived-constructor",
        [class_fragment(Some(name), Some(base), [derived_constructor], gap)],
      ),
    )
    let private_get = class_method(
      private_identifier("#name", "name"),
      [],
      block([return_statement(Some(private_value))], gap),
      gap,
      kind="get",
    )
    let private_set = class_method(
      private_identifier("#\\u006eame", "name"),
      [parameter],
      block(
        [expression_statement(infix(private_value, "=", parameter, gap))],
        gap,
      ),
      gap,
      kind="set",
    )
    let private_fields = [
      class_field(private_key, Some(value), gap),
      private_get,
      private_set,
    ]
    templates.push(
      (
        "canonical-private-pair",
        [class_fragment(Some(name), None, private_fields, gap)],
      ),
    )
    let statics : Array[Array[Fragment]] = [
      [],
      [
        expression_statement(
          infix(member_access(this_node, identifier("value")), "=", value, gap),
        ),
      ],
      [
        expression_statement(meta_property()),
        expression_statement(
          arrow_fragment(
            [],
            member_access(super_node, identifier("value")),
            gap,
          ),
        ),
      ],
      [
        condition_body(
          "WhileStatement",
          "while",
          identifier("test"),
          block([jump("BreakStatement", None)], gap),
          gap,
        ),
      ],
      [
        expression_statement(string_literal("\"use strict\"", "use strict")),
        declaration(
          "const",
          identifier("f"),
          Some(
            arrow_fragment(
              [],
              suspension(Some(value), gap, await_value=true),
              gap,
              async_function=true,
            ),
          ),
          gap,
        ),
      ],
    ]
    for index, items in statics {
      let element = class_static_block(items[:], gap)
      let tail = class_field(identifier("tail"), Some(value), gap)
      templates.push(
        (
          "static-\{index}",
          [class_fragment(Some(name), Some(base), [element, tail], gap)],
        ),
      )
    }
    let inner = class_fragment(
      None,
      None,
      [class_field(private_key, Some(value), gap), class_static_block([], gap)],
      gap,
      declaration=false,
    )
    let inner_block = class_static_block(
      [declaration("const", identifier("Inner"), Some(inner), gap)],
      gap,
    )
    templates.push(
      (
        "nested-private-owner",
        [
          class_fragment(
            Some(name),
            None,
            [class_field(private_key, Some(value), gap), inner_block],
            gap,
          ),
        ],
      ),
    )
    let dense : Array[Fragment] = []
    for index in 0..<8 {
      dense.push(
        class_field(
          private_identifier("#p\{index}", "p\{index}"),
          Some(value),
          gap,
        ),
      )
    }
    dense.push(
      class_static_block(
        [
          expression_statement(
            member_access(this_node, private_identifier("#p0", "p0")),
          ),
        ],
        gap,
      ),
    )
    templates.push(
      ("dense-private", [class_fragment(Some(name), None, dense[:], gap)]),
    )
    let computed_class = class_fragment(
      Some(name),
      None,
      [class_field(meta_property(), Some(value), gap, computed=true)],
      gap,
    )
    templates.push(
      (
        "ordinary-caller-key",
        [
          function_fragment(
            Some(identifier("f" + suffix)),
            [],
            block([computed_class], gap),
            gap,
            declaration=true,
          ),
        ],
      ),
    )
    for flavor in 0..<2 {
      let heritage_key = suspension(Some(value), gap, await_value=flavor == 0)
      let element = class_field(heritage_key, Some(value), gap, computed=true)
      let nested = class_fragment(Some(name), None, [element], gap)
      templates.push(
        (
          "suspension-caller-key-\{flavor}",
          [
            function_fragment(
              Some(identifier("f" + suffix)),
              [],
              block([nested], gap),
              gap,
              declaration=true,
              async_function=flavor == 0,
              generator=flavor == 1,
            ),
          ],
        ),
      )
      let inherited = class_fragment(
        Some(name),
        Some(grouped(heritage_key, preserve_parens)),
        [class_static_block([], gap)],
        gap,
      )
      templates.push(
        (
          "suspension-caller-heritage-\{flavor}",
          [
            function_fragment(
              Some(identifier("h" + suffix)),
              [],
              block([inherited], gap),
              gap,
              declaration=true,
              async_function=flavor == 0,
              generator=flavor == 1,
            ),
          ],
        ),
      )
    }
    let in_expression = infix(identifier("key"), "in", identifier("map"), gap)
    let field_island = class_fragment(
      None,
      None,
      [class_field(in_expression, Some(in_expression), gap, computed=true)],
      gap,
      declaration=false,
    )
    let method_island = class_fragment(
      None,
      None,
      [
        class_method(
          identifier("m"),
          [default_pattern(parameter, in_expression, gap)],
          block([return_statement(Some(in_expression))], gap),
          gap,
        ),
      ],
      gap,
      declaration=false,
    )
    let static_island = class_fragment(
      None,
      None,
      [
        class_static_block(
          [declaration("const", parameter, Some(in_expression), gap)],
          gap,
        ),
      ],
      gap,
      declaration=false,
    )
    let heritage_island = class_fragment(
      None,
      Some(grouped(in_expression, preserve_parens)),
      [],
      gap,
      declaration=false,
    )
    for
      island_index, island in [
        field_island, method_island, static_island, heritage_island,
      ] {
      templates.push(
        (
          "no-in-class-island-\{island_index}",
          [
            classic_for(
              Some(infix(identifier("target"), "=", island, gap)),
              None,
              None,
              empty_statement(),
              gap,
            ),
          ],
        ),
      )
    }
    let parameter_class = class_fragment(
      None,
      Some(base),
      [
        ordinary_constructor,
        class_field(
          identifier("target"),
          Some(arrow_fragment([], meta_property(), gap)),
          gap,
        ),
      ],
      gap,
      declaration=false,
    )
    templates.push(
      (
        "class-in-caller-parameter",
        [
          function_fragment(
            Some(identifier("p" + suffix)),
            [default_pattern(parameter, parameter_class, gap)],
            block([return_statement(Some(parameter))], gap),
            gap,
            declaration=true,
          ),
        ],
      ),
    )
    if resource_management == Tc39V1 {
      let resource = declaration(
        "using",
        identifier("resource"),
        Some(value),
        gap,
      )
      templates.push(
        (
          "static-resource-profile",
          [
            class_fragment(
              Some(name),
              None,
              [class_static_block([resource], gap)],
              gap,
            ),
          ],
        ),
      )
    }
    for (case_name, statements) in templates {
      result.push(
        finish_case(
          "\{case_name}-trivia-\{variant}-seed-\{seed}",
          statements[:],
          source_type,
          preserve_parens,
          gap,
          resource_management~,
        ),
      )
    }
  }
  result
}
