///|
/// Scalar grammar permissions, independent of any function's allocated syntax.
#valtype
priv struct GrammarFrame {
  functions : Int32
  new_target : Bool
  super_property : Bool
  super_call : Bool
  await_context : Bool
  yield_context : Bool
  in_parameters : Bool
  class_initializer : ClassInitializer
  in_namespace : Bool
  strict : Bool
  loops : Int32
  switches : Int32
  label_base : Int32
}

///|
fn Context::save_frame(self : Context) -> GrammarFrame {
  {
    functions: self.functions,
    new_target: self.new_target,
    super_property: self.super_property,
    super_call: self.super_call,
    await_context: self.await_context,
    yield_context: self.yield_context,
    in_parameters: self.in_parameters,
    class_initializer: self.class_initializer,
    in_namespace: self.in_namespace,
    strict: self.strict,
    loops: self.loops,
    switches: self.switches,
    label_base: self.label_base,
  }
}

///|
fn Context::restore_frame(self : Context, frame : GrammarFrame) -> Unit {
  self.functions = frame.functions
  self.new_target = frame.new_target
  self.super_property = frame.super_property
  self.super_call = frame.super_call
  self.await_context = frame.await_context
  self.yield_context = frame.yield_context
  self.in_parameters = frame.in_parameters
  self.class_initializer = frame.class_initializer
  self.in_namespace = frame.in_namespace
  self.strict = frame.strict
  self.loops = frame.loops
  self.switches = frame.switches
  self.label_base = frame.label_base
}

///|
/// Table frontiers plus the only grouping record which may be extended in place.
#valtype
priv struct ParserState {
  current : @lexer.Token
  depth : Int32
  frame : GrammarFrame
  diagnostics : Int32
  scratch : Int32
  quasi_scratch : Int32
  labels : Int32
  legacy_directives : Int32
  parameters : Int32
  parameter_slots : Int32
  groups : Int32
  last_group_id : UInt32
  last_group_span : @source.Span
  rest_commas : Int32
  cover_errors : Int32
}

///|
#valtype
priv struct ParserCheckpointMark {
  nonce : UInt64
}

///|
/// Owning composite checkpoint; work, nonce and scalar rejection cache survive it.
#valtype
priv struct ParserCheckpoint {
  owner : Context
  nonce : UInt64
  depth : Int32
  lexer : @lexer.Checkpoint
  ast : @ast.Checkpoint
  state : ParserState
}

///|
#derive(Debug)
priv suberror ParserCheckpointError {
  ForeignContext
  Expired
  NotLatest
}

///|
/// Immutable placeholder releases payload references from discarded diagnostics.
let rewind_placeholder : @diagnostics.Diagnostic = @diagnostics.Diagnostic(
  UnexpectedToken,
  { start: 0, end: 0, },
)

///|
fn Context::save_state(self : Context) -> ParserState {
  let last = self.groups.length() - 1
  {
    current: self.current,
    depth: self.depth,
    frame: self.save_frame(),
    diagnostics: self.diagnostics.length(),
    scratch: self.scratch.length(),
    quasi_scratch: self.quasi_scratch.length(),
    labels: self.labels.length(),
    legacy_directives: self.legacy_directives.length(),
    parameters: self.parameter_scratch.length(),
    parameter_slots: self.parameter_slots.length(),
    groups: self.groups.length(),
    last_group_id: if last >= 0 {
      self.groups[last].id.raw()
    } else {
      @ast.NULL_NODE
    },
    last_group_span: if last >= 0 {
      self.groups[last].span
    } else {
      { start: 0, end: 0, }
    },
    rest_commas: self.rest_commas.length(),
    cover_errors: self.cover_errors.length(),
  }
}

///|
/// Begin all participants, removing an earlier marker if a later begin fails.
fn Context::checkpoint(self : Context) -> ParserCheckpoint raise {
  self.charge(4)
  if self.checkpoint_nonce == 0xffffffffffffffffUL {
    raise ParseStop::WorkLimit
  }
  self.reserve_scratch(1)
  let active = match self.active_checkpoints {
    Some(active) => active
    None => {
      let active : Array[ParserCheckpointMark] = []
      self.active_checkpoints = Some(active)
      active
    }
  }
  if active.length() >= self.max_depth {
    raise ParseStop::WorkLimit
  }
  let lexer = self.scanner.checkpoint_current(self.current) catch {
    @lexer.CheckpointError::LimitExceeded => raise ParseStop::WorkLimit
    error => raise error
  }
  let ast = self.builder.checkpoint() catch {
    error => {
      self.scanner.rewind(lexer)
      match error {
        @ast.CheckpointError::LimitExceeded => raise ParseStop::WorkLimit
        _ => raise error
      }
    }
  }
  self.checkpoint_nonce += 1UL
  let checkpoint : ParserCheckpoint = {
    owner: self,
    nonce: self.checkpoint_nonce,
    depth: active.length(),
    lexer,
    ast,
    state: self.save_state(),
  }
  active.push({ nonce: checkpoint.nonce, })
  checkpoint
}

///|
/// Validate every owner/frontier/latest rule before mutating any participant.
fn Context::checkpoint_stack(
  self : Context,
  checkpoint : ParserCheckpoint,
  latest~ : Bool,
) -> Array[ParserCheckpointMark] raise {
  if !physical_equal(self, checkpoint.owner) {
    raise ParserCheckpointError::ForeignContext
  }
  guard self.active_checkpoints is Some(active) else {
    raise ParserCheckpointError::Expired
  }
  if checkpoint.depth < 0 ||
    checkpoint.depth >= active.length() ||
    active[checkpoint.depth].nonce != checkpoint.nonce {
    raise ParserCheckpointError::Expired
  }
  if latest && checkpoint.depth != active.length() - 1 {
    raise ParserCheckpointError::NotLatest
  }
  let state = checkpoint.state
  if state.diagnostics > self.diagnostics.length() ||
    state.scratch > self.scratch.length() ||
    state.quasi_scratch > self.quasi_scratch.length() ||
    state.labels > self.labels.length() ||
    state.legacy_directives > self.legacy_directives.length() ||
    state.parameters > self.parameter_scratch.length() ||
    state.parameter_slots > self.parameter_slots.length() ||
    state.groups > self.groups.length() ||
    state.rest_commas > self.rest_commas.length() ||
    state.cover_errors > self.cover_errors.length() {
    raise ParserCheckpointError::Expired
  }
  self.scanner.preflight_checkpoint(checkpoint.lexer, latest~)
  if state.groups > 0 &&
    self.groups[state.groups - 1].id.raw() != state.last_group_id {
    raise ParserCheckpointError::Expired
  }
  self.builder.preflight_checkpoint(checkpoint.ast, latest~)
  active
}

///|
fn Context::commit(self : Context, checkpoint : ParserCheckpoint) -> Unit raise {
  let active = self.checkpoint_stack(checkpoint, latest=true)
  self.scanner.commit(checkpoint.lexer)
  self.builder.commit(checkpoint.ast)
  active.truncate(checkpoint.depth)
}

///|
/// Restore only scalar state and table lengths, clearing discarded payload owners.
fn Context::rewind(self : Context, checkpoint : ParserCheckpoint) -> Unit raise {
  let active = self.checkpoint_stack(checkpoint, latest=false)
  self.scanner.rewind(checkpoint.lexer)
  self.builder.rewind(checkpoint.ast)
  let state = checkpoint.state
  self.current = state.current
  self.depth = state.depth
  self.restore_frame(state.frame)
  self.diagnostics.truncate(state.diagnostics)
  self.diagnostics.release_unused(placeholder=rewind_placeholder)
  self.scratch.truncate(state.scratch)
  self.quasi_scratch.truncate(state.quasi_scratch)
  self.labels.truncate(state.labels)
  self.legacy_directives.truncate(state.legacy_directives)
  self.parameter_scratch.truncate(state.parameters)
  self.parameter_slots.truncate(state.parameter_slots)
  self.groups.truncate(state.groups)
  if state.groups > 0 {
    let group = self.groups[state.groups - 1]
    self.groups[state.groups - 1] = { ..group, span: state.last_group_span, }
  }
  self.rest_commas.truncate(state.rest_commas)
  self.cover_errors.truncate(state.cover_errors)
  active.truncate(checkpoint.depth)
}
