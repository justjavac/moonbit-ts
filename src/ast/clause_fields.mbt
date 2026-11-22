///|
/// Project clause, jump and labeled statement fields from three hot words.
fn project_clause(
  extras : Array[UInt32],
  kind : NodeKind,
  node : HotNode,
) -> NodeData raise AstError {
  match kind {
    SwitchStatement =>
      NodeData::SwitchStatement(
        NodeId(node.p0),
        payload_range(extras, node.p1, node.p2),
      )
    SwitchCase =>
      NodeData::SwitchCase(
        optional_node(node.p0),
        payload_range(extras, node.p1, node.p2),
      )
    TryStatement =>
      NodeData::TryStatement(
        NodeId(node.p0),
        optional_node(node.p1),
        optional_node(node.p2),
      )
    CatchClause =>
      NodeData::CatchClause(optional_node(node.p0), NodeId(node.p1))
    WithStatement => NodeData::WithStatement(NodeId(node.p0), NodeId(node.p1))
    ThrowStatement => NodeData::ThrowStatement(NodeId(node.p0))
    BreakStatement => NodeData::BreakStatement(optional_node(node.p0))
    ContinueStatement => NodeData::ContinueStatement(optional_node(node.p0))
    LabeledStatement =>
      NodeData::LabeledStatement(NodeId(node.p0), NodeId(node.p1))
    DebuggerStatement => NodeData::DebuggerStatement
    _ => raise InvalidPayload
  }
}
