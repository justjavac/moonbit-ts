///|
test "module extension versions configure both native frontend commands" {
  let phases : Array[(String, @ts.SourcePhaseImports)] = [
    ("off", Disabled),
    ("tc39-v1", Tc39V1),
    ("yuku-v1", YukuV1),
  ]
  let deferred : Array[(String, @ts.DeferredImports)] = [
    ("off", Disabled),
    ("tc39-v1", Tc39V1),
  ]
  let assertions : Array[(String, @ts.ImportAssertions)] = [
    ("off", Disabled),
    ("legacy-2021", Legacy2021),
  ]
  for mode in [Parse, Print, Strip] {
    for (spelling, expected) in phases {
      assert_eq(
        options(mode, ["entry.mjs", "--source-phase", spelling]).source_phase,
        expected,
      )
    }
    for (spelling, expected) in deferred {
      assert_eq(
        options(mode, ["entry.mjs", "--deferred-imports", spelling]).deferred_imports,
        expected,
      )
    }
    for (spelling, expected) in assertions {
      assert_eq(
        options(mode, ["entry.mjs", "--import-assertions", spelling]).import_assertions,
        expected,
      )
    }
  }
}

///|
test "module extension options reject versions from a different profile" {
  for mode in [Parse, Print, Strip] {
    for
      (option, value, expected) in [
        (
          "--source-phase", "legacy-2021", "Unknown source-phase version legacy-2021.",
        ),
        (
          "--deferred-imports", "yuku-v1", "Unknown deferred-imports version yuku-v1.",
        ),
        (
          "--import-assertions", "tc39-v1", "Unknown import-assertions version tc39-v1.",
        ),
      ] {
      try options(mode, ["entry.mjs", option, value]) catch {
        Usage(message) => assert_eq(message, expected)
      } noraise {
        _ => fail("unexpectedly accepted \{option} \{value}")
      }
    }
  }
}
