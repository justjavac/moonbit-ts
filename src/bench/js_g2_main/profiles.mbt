///|
#derive(Debug)
priv enum ProbeProfile {
  Standard
  ResourceManagement
  Tc39ModulePhases
  YukuModulePhases
  LegacyAssertions
}

///|
let extension_cases : ReadOnlyArray[(String, String, ProbeProfile, Bool)] = [
  ("await-using-contexts.js", "Script", ResourceManagement, true),
  ("commonjs/using-declaration.js", "CommonJs", ResourceManagement, true),
  ("using-identifier-contexts.js", "Script", ResourceManagement, true),
  ("using-var.js", "Script", ResourceManagement, false),
  ("using-var.js", "CommonJs", ResourceManagement, true),
  ("await-using-lexical-error.module.js", "Module", ResourceManagement, false),
  ("import-defer-original.module.js", "Module", Tc39ModulePhases, true),
  ("import-source-from-binding.module.js", "Module", Tc39ModulePhases, true),
  ("import-phase-call-options.module.js", "Module", Tc39ModulePhases, false),
  ("import-phase-call-options.module.js", "Module", YukuModulePhases, true),
  (
    "import-assertion-line-terminator-invalid.module.js",
    "Module",
    LegacyAssertions,
    false,
  ),
]

///|
fn extension_matrix(cases : Array[Json]) -> Json raise {
  let entries : Map[String, (String, Json)] = Map([])
  for fixture in cases {
    guard fixture
      is {
        "path": String(path),
        "source": String(source),
        "snapshot": snapshot,
        ..
      } else {
      fail("missing extension fixture source")
    }
    entries[path] = (source, snapshot)
  }
  let records : Array[Json] = []
  for (filename, goal, profile, accepts) in extension_cases {
    let name = "test/parser/misc/js/" + filename
    let (source, snapshot) = entries[name]
    records.push(
      report_case(
        name,
        source,
        goal,
        accepts,
        records.length(),
        snapshot~,
        profile~,
      ),
    )
  }
  {
    "backend": "native",
    "corpus": "locked-yuku-explicit-profiles",
    "records": records,
  }
}
