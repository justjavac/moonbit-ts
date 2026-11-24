///|
/// Complete independent source/AST expectation; no parser or builder dependency.
pub struct Case {
  family : Int32
  source : Bytes
  expected : Json
  module_only : Bool
  supported_tc39 : Bool
  attribute_syntax : String
}

///|
/// Adapt only the expected root goal while sharing immutable modeled children.
pub fn Case::for_goal(self : Case, is_module~ : Bool) -> Json {
  guard self.expected
    is { "program": { "start": start, "end": end, "body": body, .. }, .. } else {
    abort("independent module program absent")
  }
  {
    "program": {
      "type": "Program",
      "start": start,
      "end": end,
      "sourceType": if is_module {
        "module"
      } else {
        "script"
      },
      "hashbang": null,
      "body": body,
    },
    "comments": [],
    "diagnostics": [],
  }
}
