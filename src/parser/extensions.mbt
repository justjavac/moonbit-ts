///|
/// Select the resource-management grammar independently of the ES2025 baseline.
///
/// Disabled is the default. Tc39V1 refers to the SHA256-locked TC39 explicit
/// resource-management draft in third_party/resource_management/manifest.json.
/// Tc39V1 enables using / await-using as documented in RESOURCE_MANAGEMENT.md.
#derive(Debug, Eq)
pub(all) enum ResourceManagement {
  Disabled
  Tc39V1
}

///|
/// Version of source-phase imports, independently disabled by default.
///
/// Tc39V1 pins 360899f1a810d9d68753ea5e968bad51365ea510: one binding,
/// one dynamic argument, no trailing comma or static attributes. YukuV1 pins
/// f215d1f25322751162ec46219dfde5c7314396c4 and also permits dynamic options,
/// trailing commas and static attributes. See docs/MODULE_EXPRESSIONS.md.
#derive(Debug, Eq)
pub(all) enum SourcePhaseImports {
  Disabled
  Tc39V1
  YukuV1
}

///|
/// Version of deferred imports: namespace-only static syntax and dynamic options.
///
/// Tc39V1 pins 6fefd29d9698595d4e345fee226c78ecb03e2a25. Configuration is
/// immutable across grammar frames; selecting it never executes a module.
#derive(Debug, Eq)
pub(all) enum DeferredImports {
  Disabled
  Tc39V1
}

///|
/// Legacy static assert clauses, separately versioned from standard with clauses.
///
/// Legacy2021 pins 69183bda2ecbac7f7ed71d961d8d8820c56e3c0b. No line
/// terminator may occur between the module specifier and assert; keys are
/// identifier/string names, values are strings, and canonical keys are unique.
#derive(Debug, Eq)
pub(all) enum ImportAssertions {
  Disabled
  Legacy2021
}
