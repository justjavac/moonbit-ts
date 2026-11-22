///|
/// Project control records using direct IDs or bounded shared cold words.
fn Tree::control_data(
  self : Tree,
  kind : NodeKind,
  node : HotNode,
) -> NodeData raise AstError {
  match kind {
    IfStatement =>
      NodeData::IfStatement(
        NodeId(node.p0),
        NodeId(node.p1),
        optional_node(node.p2),
      )
    WhileStatement => NodeData::WhileStatement(NodeId(node.p0), NodeId(node.p1))
    DoWhileStatement =>
      NodeData::DoWhileStatement(NodeId(node.p0), NodeId(node.p1))
    ForStatement => {
      let first = node.p0.reinterpret_as_int()
      if first < 0 ||
        first > self.extras.length() ||
        4 > self.extras.length() - first {
        raise InvalidPayload
      }
      NodeData::ForStatement(
        optional_node(self.extras[first]),
        optional_node(self.extras[first + 1]),
        optional_node(self.extras[first + 2]),
        NodeId(self.extras[first + 3]),
      )
    }
    ForInStatement =>
      NodeData::ForInStatement(
        NodeId(node.p0),
        NodeId(node.p1),
        NodeId(node.p2),
      )
    ForOfStatement =>
      NodeData::ForOfStatement(
        NodeId(node.p0),
        NodeId(node.p1),
        NodeId(node.p2),
        ((node.kind_flags >> 16) & FOR_AWAIT) != 0U,
      )
    _ => raise InvalidPayload
  }
}
