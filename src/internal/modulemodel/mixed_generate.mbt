///|
/// Mix every import/export family with independently named module context islands.
pub fn generate_mixed(seed : UInt64) -> Array[MixedCase] raise {
  let imports = @importmodel.generate(seed)
  let exports = @exportmodel.generate(seed + 79UL)
  let export_families : Map[Int32, Array[@exportmodel.Case]] = Map([])
  for case in exports {
    match export_families.get(case.family) {
      Some(cases) => cases.push(case)
      None => export_families[case.family] = [case]
    }
  }
  assert_eq(imports.length(), 9 * 720)
  assert_eq(export_families.length(), 14)
  let result : Array[MixedCase] = []
  for import_family in 0..<9 {
    for export_family in 0..<14 {
      let candidates = export_families[export_family]
      for variant in 0..<5 {
        for profile in 0..<3 {
          let exported = candidates[(
              import_family * 97 + variant * 43 + profile * 17
            ) %
            candidates.length()]
          let exported_bindings = top_bindings(exported.expected)
          let slot = (variant * 137 + export_family * 47 + profile * 113) % 720
          let mut imported : @importmodel.Case? = None
          for attempt in 0..<720 {
            let candidate = imports[import_family * 720 + (slot + attempt) % 720]
            if disjoint(top_bindings(candidate.expected), exported_bindings) {
              imported = Some(candidate)
              break
            }
          }
          let imported = imported.unwrap()
          let output : MixedWriter = {
            bytes: @buffer.Buffer(),
            body: [],
            comments: [],
            clauses: [],
            parts: [],
            bindings: Map([]),
          }
          if variant % 2 == 0 {
            output.append(
              imported.source,
              imported.expected,
              if imported.attributes_present {
                "with"
              } else {
                "absent"
              },
              "import-\{import_family}",
            )
            output.append(
              exported.source,
              exported.expected,
              if exported.attributes_present {
                "with"
              } else {
                "absent"
              },
              "export-\{export_family}",
            )
          } else {
            output.append(
              exported.source,
              exported.expected,
              if exported.attributes_present {
                "with"
              } else {
                "absent"
              },
              "export-\{export_family}",
            )
            output.append(
              imported.source,
              imported.expected,
              if imported.attributes_present {
                "with"
              } else {
                "absent"
              },
              "import-\{import_family}",
            )
          }
          let gap = if variant % 2 == 0 { " " } else { "\r\n" }
          let name : Name = Identifier("island_fn", "island_fn")
          let literal : Name = match variant {
            0 => Literal("'m'", @json.to_json("m"))
            1 => Literal("'λ'", @json.to_json("λ"))
            2 => Literal("'😀'", @json.to_json("😀"))
            3 => Literal("'\\uD800'", ({ "utf16": [55296] } : Json))
            _ => Literal("'\\u006d'", @json.to_json("m"))
          }
          let mode = if profile == 2 { variant } else { variant % 3 }
          let forwarded = compose(4, name, literal, mode, gap)
          output.append(
            forwarded.source,
            forwarded.expected,
            forwarded.attribute_syntax,
            "reexport",
          )
          if profile != 0 {
            let phased = compose(
              if variant % 2 == 0 {
                1
              } else {
                2
              },
              Identifier("phase_value", "phase_value"),
              literal,
              if profile == 2 {
                mode
              } else {
                0
              },
              gap,
            )
            output.append(
              phased.source,
              phased.expected,
              phased.attribute_syntax,
              "static-phase",
            )
          }
          let dynamic = compose(
            match profile {
              0 => 6
              1 => 7
              _ => 8
            },
            name,
            literal,
            if profile == 1 {
              0
            } else {
              variant
            },
            gap,
          )
          output.append(dynamic.source, dynamic.expected, "none", "dynamic")
          let function_case = compose(10, name, literal, 0, gap)
          output.append(
            function_case.source,
            function_case.expected,
            "none",
            "meta-function",
          )
          let phase = if profile == 0 { "" } else { "source" }
          let options = if profile == 2 { variant } else { 0 }
          let arrow = compose(
            12,
            Identifier("argument", "argument"),
            literal,
            options,
            gap,
            dynamic_phase=phase,
          )
          output.append(arrow.source, arrow.expected, "none", "arrow")
          let class_node = compose(
            14,
            Identifier("field", "field"),
            literal,
            options,
            gap,
            class_name="Island",
            dynamic_phase=phase,
          )
          output.append(
            class_node.source,
            class_node.expected,
            "none",
            "class-field",
          )
          let no_in = compose(
            15,
            name,
            literal,
            options,
            gap,
            dynamic_phase=phase,
          )
          output.append(no_in.source, no_in.expected, "none", "for-no-in")
          for (label, island) in mixed_islands(gap) {
            output.append(island.source, island.expected, "none", label)
          }
          result.push(
            output.finish(profile, import_family, export_family, variant),
          )
        }
      }
    }
  }
  assert_eq(result.length(), 9 * 14 * 5 * 3)
  result
}
