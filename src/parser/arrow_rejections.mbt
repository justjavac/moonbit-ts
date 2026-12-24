///|
/// Scalar cache identity; no provisional syntax or diagnostic owner can escape.
#valtype
#derive(Eq)
priv struct ArrowKey {
  offset : Int32
  context : UInt32
}

///|
#valtype
priv struct ArrowRejection {
  key : ArrowKey
}

///|
/// Include every grammar permission used by arrow classification and its header.
fn Context::arrow_key(self : Context, allow_in : Bool) -> ArrowKey {
  let goal : UInt32 = match self.scanner.current_goal() {
    Div => 0U
    RegExp => 1U
    TemplateTail => 2U
    RegExpOrTemplateTail => 3U
    JsxTag => 4U
    JsxText => 5U
    JsxAttribute => 6U
  }
  let lang : UInt32 = match self.lang {
    JavaScript => 0U
    Jsx => 1U
    TypeScript => 2U
    Tsx => 3U
  }
  let source : UInt32 = match self.source_type {
    Module => 0U
    Script => 1U
    CommonJs => 2U
  }
  {
    offset: self.current.span.start,
    context: goal |
    (lang << 3) |
    (source << 5) |
    (if allow_in { 1U << 7 } else { 0U }) |
    (if self.strict { 1U << 8 } else { 0U }) |
    (if self.await_context { 1U << 9 } else { 0U }) |
    (if self.yield_context { 1U << 10 } else { 0U }) |
    (if self.in_parameters { 1U << 11 } else { 0U }) |
    (if self.return_allowed() { 1U << 12 } else { 0U }) |
    (if self.new_target { 1U << 13 } else { 0U }) |
    (if self.super_property { 1U << 14 } else { 0U }) |
    (if self.super_call { 1U << 15 } else { 0U }) |
    (if self.resource_management == Tc39V1 { 1U << 16 } else { 0U }) |
    (self.class_initializer.id() << 17) |
    (
      (match self.source_phase {
        Disabled => 0U
        Tc39V1 => 1U
        YukuV1 => 2U
      }) <<
      19
    ) |
    (if self.deferred_imports == Tc39V1 { 1U << 21 } else { 0U }) |
    (if self.import_assertions == Legacy2021 { 1U << 22 } else { 0U }),
  }
}

///|
/// Mix high context bits into low slot bits before power-of-two indexing.
fn arrow_slot(key : ArrowKey, mask : Int32) -> Int32 {
  let hash = (key.offset.reinterpret_as_uint() * 0x9e3779b1U) ^
    (key.context * 0x85ebca6bU)
  (hash ^ (hash >> 16)).reinterpret_as_int() & mask
}

///|
/// Probe charged inline slots; at most half are occupied and exact keys decide hits.
fn Context::arrow_rejection_slot(
  self : Context,
  cache : Array[ArrowRejection],
  key : ArrowKey,
) -> Int32 raise ParseStop {
  let mask = cache.length() - 1
  for slot = arrow_slot(key, mask), probes = 0; probes < cache.length(); {
    self.charge(1)
    let entry = cache[slot].key
    if entry.offset < 0 || entry == key {
      return slot
    }
    continue (slot + 1) & mask, probes + 1
  } nobreak {
    raise WorkLimit
  }
}

///|
fn Context::arrow_rejected(
  self : Context,
  key : ArrowKey,
) -> Bool raise ParseStop {
  self.charge(1)
  if self.rejected_arrows is Some(cache) {
    cache[self.arrow_rejection_slot(cache, key)].key == key
  } else {
    false
  }
}

///|
/// Grow only scalar cache entries; AST/token/comment/text tables are never copied.
fn Context::reject_arrow(
  self : Context,
  key : ArrowKey,
) -> Unit raise ParseStop {
  self.charge(1)
  let cache = match self.rejected_arrows {
    Some(cache) => cache
    None => {
      self.charge(8)
      self.reserve_scratch(8)
      let cache = Array::make(8, { key: { offset: -1, context: 0U, }, })
      self.rejected_arrows = Some(cache)
      cache
    }
  }
  let cache = if self.arrow_rejection_count >= cache.length() / 2 &&
    cache.length() < 8192 {
    let capacity = cache.length() * 2
    self.charge(capacity + cache.length())
    self.reserve_scratch(capacity)
    let grown = Array::make(capacity, { key: { offset: -1, context: 0U, }, })
    for entry in cache {
      if entry.key.offset >= 0 {
        let slot = self.arrow_rejection_slot(grown, entry.key)
        grown[slot] = entry
      }
    }
    self.rejected_arrows = Some(grown)
    grown
  } else {
    cache
  }
  let slot = self.arrow_rejection_slot(cache, key)
  if cache[slot].key == key {
    return
  }
  // At the fixed 4096-entry bound, new decisions can be forgotten without
  // changing acceptance. Keep an empty probe terminator and charge each retry.
  if self.arrow_rejection_count >= cache.length() / 2 {
    return
  }
  cache[slot] = { key, }
  self.arrow_rejection_count += 1
}
