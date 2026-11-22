///|
/// Select the resource-management grammar independently of the ES2025 baseline.
///
/// Disabled is the default. Tc39V1 refers to the SHA256-locked TC39 explicit
/// resource-management draft in third_party/resource_management/manifest.json.
/// The option is reserved for the complete using /
/// await-using implementation in P2-03.06. Selecting it currently returns a
/// structured UnsupportedSyntax diagnostic before scanning; it never silently
/// enables only part of the extension. See docs/RESOURCE_MANAGEMENT.md.
#derive(Debug, Eq)
pub(all) enum ResourceManagement {
  Disabled
  Tc39V1
}
