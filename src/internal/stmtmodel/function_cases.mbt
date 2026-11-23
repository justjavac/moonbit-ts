///|
/// Generate function-stage expectations directly from grammar-owned fragments.
pub fn generate_functions(
  seed : UInt64,
  source_type~ : @parser.SourceType,
  preserve_parens~ : Bool,
  resource_management~ : @parser.ResourceManagement = Disabled,
) -> Array[Case] {
  let suffix = ((seed * 6364136223846793005UL + 1442695040888963407UL) >> 32).to_string()
  let name = identifier("f" + suffix)
  let parameter = identifier("a" + suffix)
  let other = identifier("b" + suffix)
  let rest = identifier("r" + suffix)
  let iterable = identifier("items" + suffix)
  let value = number((seed & 15UL).to_int() + 1)
  let result : Array[Case] = []
  for variant, gap in [" ", "\n", "\r\n", "/*gap*/", "/*\n*/", "\u{2028}"] {
    let templates : Array[(String, Array[Fragment])] = []
    let plain_body = block([return_statement(Some(parameter))], gap)
    let array = array_fragment(
      [
        Some(default_pattern(parameter, value, gap)),
        None,
        Some(argument_element(rest, rest=true, pattern=true)),
      ],
      gap,
      pattern=true,
    )
    let object = object_fragment(
      [
        pattern_property(
          identifier("key"),
          default_pattern(parameter, value, gap),
          gap,
        ),
        pattern_property(
          infix(identifier("key"), "in", iterable, gap),
          other,
          gap,
          computed=true,
        ),
        argument_element(rest, rest=true, pattern=true),
      ],
      gap,
      pattern=true,
    )
    let shorthand = object_fragment(
      [pattern_property(parameter, parameter, gap, shorthand=true)],
      gap,
      pattern=true,
    )
    let parameters : Array[Array[Fragment]] = [
      [parameter],
      [default_pattern(parameter, value, gap)],
      [array],
      [object],
      [shorthand, argument_element(rest, rest=true, pattern=true)],
    ]
    for flavor in 0..<4 {
      let asynchronous = (flavor & 1) != 0
      let generator = (flavor & 2) != 0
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
          expression_statement(suspension(None, gap, await_value=false)),
        )
        statements.push(
          expression_statement(
            suspension(Some(parameter), gap, await_value=false, delegate=true),
          ),
        )
      }
      statements.push(
        return_statement(Some(arrow_fragment([], meta_property(), gap))),
      )
      let body = block(statements[:], gap)
      for parameter_index, params in parameters {
        templates.push(
          (
            "function-declaration-\{flavor}-params-\{parameter_index}",
            [
              function_fragment(
                Some(name),
                params[:],
                body,
                gap,
                declaration=true,
                async_function=asynchronous,
                generator~,
              ),
            ],
          ),
        )
      }
      let expression = function_fragment(
        None,
        [parameter, argument_element(rest, rest=true, pattern=true)],
        body,
        gap,
        declaration=false,
        async_function=asynchronous,
        generator~,
      )
      templates.push(
        (
          "function-expression-\{flavor}",
          [declaration("const", name, Some(expression), gap)],
        ),
      )
      let dense : Array[Fragment] = []
      for index in 0..<64 {
        dense.push(identifier("p\{index}"))
      }
      templates.push(
        (
          "dense-formals-\{flavor}",
          [
            function_fragment(
              Some(name),
              dense[:],
              block([return_statement(Some(identifier("p0")))], gap),
              gap,
              declaration=true,
              async_function=asynchronous,
              generator~,
            ),
          ],
        ),
      )
    }
    for asynchronous in [false, true] {
      for parameter_index, params in parameters {
        templates.push(
          (
            "arrow-pattern-\{asynchronous}-\{parameter_index}",
            [
              declaration(
                "const",
                name,
                Some(
                  arrow_fragment(
                    params[:],
                    plain_body,
                    gap,
                    async_function=asynchronous,
                    expression=false,
                  ),
                ),
                gap,
              ),
            ],
          ),
        )
      }
      let arrow_body = if asynchronous {
        suspension(Some(parameter), gap, await_value=true)
      } else {
        infix(parameter, "+", value, gap)
      }
      templates.push(
        (
          "arrow-single-\{asynchronous}",
          [
            declaration(
              "const",
              name,
              Some(
                arrow_fragment(
                  [parameter],
                  arrow_body,
                  gap,
                  async_function=asynchronous,
                  single=true,
                ),
              ),
              gap,
            ),
          ],
        ),
      )
      let object_expression = object_fragment(
        [pattern_property(identifier("value"), value, gap)],
        gap,
        pattern=false,
      )
      templates.push(
        (
          "arrow-object-\{asynchronous}",
          [
            declaration(
              "const",
              name,
              Some(
                arrow_fragment(
                  [],
                  grouped(object_expression, preserve_parens),
                  gap,
                  async_function=asynchronous,
                ),
              ),
              gap,
            ),
          ],
        ),
      )
    }
    let properties : Array[Fragment] = []
    for flavor in 0..<4 {
      let asynchronous = (flavor & 1) != 0
      let generator = (flavor & 2) != 0
      let statements : Array[Fragment] = []
      let super_value = member_access(
        fragment("Super", "super", []),
        identifier("value"),
      )
      if asynchronous {
        statements.push(
          expression_statement(
            suspension(Some(super_value), gap, await_value=true),
          ),
        )
      }
      if generator {
        statements.push(
          expression_statement(
            suspension(Some(super_value), gap, await_value=false),
          ),
        )
      }
      statements.push(
        return_statement(Some(arrow_fragment([], super_value, gap))),
      )
      properties.push(
        method_property(
          identifier("m\{flavor}"),
          [
            default_pattern(parameter, super_value, gap),
            argument_element(rest, rest=true, pattern=true),
          ],
          block(statements[:], gap),
          gap,
          async_function=asynchronous,
          generator~,
        ),
      )
    }
    properties.push(
      method_property(
        identifier("value"),
        [],
        block([return_statement(Some(value))], gap),
        gap,
        kind="get",
      ),
    )
    properties.push(
      method_property(
        identifier("value"),
        [array],
        block([expression_statement(parameter)], gap),
        gap,
        kind="set",
      ),
    )
    properties.push(
      method_property(
        infix(identifier("key"), "in", iterable, gap),
        [object],
        plain_body,
        gap,
        computed=true,
      ),
    )
    templates.push(
      (
        "methods-accessors-homeobject",
        [
          declaration(
            "const",
            name,
            Some(object_fragment(properties[:], gap, pattern=false)),
            gap,
          ),
        ],
      ),
    )
    templates.push(
      (
        "binding-patterns",
        [
          block([declaration("let", array, Some(iterable), gap)], gap),
          block([declaration("const", object, Some(iterable), gap)], gap),
        ],
      ),
    )
    templates.push(
      (
        "assignment-patterns",
        [
          expression_statement(infix(array, "=", iterable, gap)),
          expression_statement(
            grouped(infix(object, "=", iterable, gap), preserve_parens),
          ),
        ],
      ),
    )
    templates.push(
      (
        "catch-patterns",
        [
          function_fragment(
            Some(name),
            [parameter],
            block(
              [
                try_statement(
                  block([], gap),
                  Some(catch_clause(Some(object), plain_body, gap)),
                  None,
                  gap,
                ),
              ],
              gap,
            ),
            gap,
            declaration=true,
          ),
        ],
      ),
    )
    let loop_body = block(
      [jump("ContinueStatement", None), jump("BreakStatement", None)],
      gap,
    )
    templates.push(
      (
        "for-patterns",
        [
          for_in_of(
            declaration("let", array, None, gap, semicolon=false),
            iterable,
            loop_body,
            of=true,
            gap,
          ),
          for_in_of(object, iterable, loop_body, of=false, gap),
          classic_for(
            Some(
              declaration("const", array, Some(iterable), gap, semicolon=false),
            ),
            None,
            None,
            block([jump("BreakStatement", None)], gap),
            gap,
          ),
        ],
      ),
    )
    let in_default = default_pattern(
      parameter,
      infix(other, "in", iterable, gap),
      gap,
    )
    let function_island = function_fragment(
      None,
      [in_default],
      plain_body,
      gap,
      declaration=false,
    )
    templates.push(
      (
        "NoIn-function-default-island",
        [
          classic_for(
            Some(infix(name, "=", function_island, gap)),
            None,
            None,
            empty_statement(),
            gap,
          ),
        ],
      ),
    )
    let arrow_island = arrow_fragment(
      [],
      infix(other, "in", iterable, gap),
      gap,
    )
    templates.push(
      (
        "NoIn-array-arrow-island",
        [
          classic_for(
            Some(
              infix(
                name,
                "=",
                array_fragment([Some(arrow_island)], gap, pattern=false),
                gap,
              ),
            ),
            None,
            None,
            empty_statement(),
            gap,
          ),
        ],
      ),
    )
    templates.push(
      (
        "unicode-escaped-bindings",
        [
          function_fragment(
            Some(name),
            [
              identifier("\u{20bb7}" + suffix),
              identifier("\\u0061" + suffix, name="a" + suffix),
            ],
            block(
              [return_statement(Some(identifier("\u{20bb7}" + suffix)))],
              gap,
            ),
            gap,
            declaration=true,
          ),
        ],
      ),
    )
    let strict = expression_statement(
      string_literal("'use strict'", "use strict"),
    )
    templates.push(
      (
        "strict-simple-formals",
        [
          function_fragment(
            Some(name),
            [parameter, other],
            block([strict, return_statement(Some(parameter))], gap),
            gap,
            declaration=true,
          ),
        ],
      ),
    )
    let async_loop = for_in_of(
      declaration("const", array, None, gap, semicolon=false),
      iterable,
      plain_body,
      of=true,
      gap,
      await_iteration=true,
    )
    templates.push(
      (
        "async-for-await-pattern",
        [
          function_fragment(
            Some(name),
            [parameter],
            block([async_loop], gap),
            gap,
            declaration=true,
            async_function=true,
          ),
        ],
      ),
    )
    templates.push(
      (
        "async-call-rejection-fallback",
        [
          expression_statement(
            call(
              identifier("async"),
              infix(
                parameter,
                "=",
                grouped(infix(other, "in", iterable, gap), preserve_parens),
                gap,
              ),
            ),
          ),
        ],
      ),
    )
    if source_type == Module {
      templates.push(
        (
          "module-top-await",
          [
            expression_statement(
              suspension(Some(iterable), gap, await_value=true),
            ),
          ],
        ),
      )
    }
    if source_type == CommonJs {
      templates.push(
        (
          "commonjs-arrow-new-target",
          [return_statement(Some(arrow_fragment([], meta_property(), gap)))],
        ),
      )
    }
    if resource_management == Tc39V1 {
      let resource = declaration("using", rest, Some(iterable), gap)
      templates.push(("resource-block", [block([resource], gap)]))
      let await_resource = declaration("await using", rest, Some(iterable), gap)
      let resource_loop = for_in_of(
        declaration("await using", rest, None, gap, semicolon=false),
        iterable,
        plain_body,
        of=true,
        gap,
        await_iteration=true,
      )
      templates.push(
        (
          "async-resource-function",
          [
            function_fragment(
              Some(name),
              [parameter],
              block([await_resource, resource_loop], gap),
              gap,
              declaration=true,
              async_function=true,
            ),
          ],
        ),
      )
      templates.push(
        (
          "using-word-operators",
          [
            expression_statement(
              infix(identifier("using"), "in", iterable, gap),
            ),
            expression_statement(
              infix(identifier("using"), "instanceof", iterable, gap),
            ),
          ],
        ),
      )
      templates.push(
        (
          "await-using-word-operator",
          [
            function_fragment(
              Some(name),
              [],
              block(
                [
                  expression_statement(
                    infix(
                      suspension(
                        Some(identifier("using")),
                        gap,
                        await_value=true,
                      ),
                      "instanceof",
                      iterable,
                      gap,
                    ),
                  ),
                ],
                gap,
              ),
              gap,
              declaration=true,
              async_function=true,
            ),
          ],
        ),
      )
    }
    for (family, items) in templates {
      result.push(
        finish_case(
          "seed=\{seed}/gap=\{variant}/\{family}",
          items[:],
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
