///|
async fn main {
  match @env.args()[1:] {
    ["reference", destination] => references(destination)
    ["fuzz"] => println(fuzz().stringify())
    _ => abort("regexp_integration_main reference <new-report.json> | fuzz")
  }
}
