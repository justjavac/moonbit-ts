///|
fn main raise {
  let source = @ts.SourceText(
    b"const answer = 1 + 2;",
    file_id=@ts.FileId::from_index(7).unwrap(),
  )
  let builder = @ts.Builder(source)
  let name = builder.identifier({ start: 6, end: 12, })
  let one = builder.number({ start: 15, end: 16, })
  let two = builder.number({ start: 19, end: 20, })
  let sum = builder.binary(one, two, Add, { start: 15, end: 20, })
  let declaration = builder.declarator(name, Some(sum), { start: 6, end: 20, })
  let variables = builder.variables(Const, builder.list([declaration]), {
    start: 0,
    end: 21,
  })
  let root = builder.program(builder.list([variables]), { start: 0, end: 21, })
  let tree = builder.finish(root)
  tree.validate()
  let result : Json = {
    "nodes": tree.node_count(),
    "root_kind_id": tree.kind(root).id(),
    "binding": @utf8.decode(tree.raw_text(name)),
  }
  println(result.stringify())
}
