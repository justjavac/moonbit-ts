///|
/// Count logical live entries across every reusable grammar and parser transaction table.
fn Context::scratch_size(self : Context) -> Int32 {
  self.scratch.length() +
  self.quasi_scratch.length() +
  self.labels.length() +
  self.legacy_directives.length() +
  self.parameter_scratch.length() +
  self.parameter_slots.length() +
  self.class_private_slots.length() +
  self.groups.length() +
  self.rest_commas.length() +
  self.cover_errors.length() +
  (match self.active_checkpoints {
    Some(active) => active.length()
    None => 0
  }) +
  (match self.rejected_arrows {
    Some(cache) => cache.length()
    None => 0
  })
}

///|
/// Preflight an addition, including the overlap of old and newly grown cache tables.
fn Context::reserve_scratch(
  self : Context,
  amount : Int32,
) -> Unit raise ParseStop {
  if amount < 0 || amount > self.max_scratch - self.scratch_size() {
    raise ScratchLimit
  }
}

///|
/// Append a grammar entry only after the shared logical live limit permits it.
fn[T] Context::scratch_push(
  self : Context,
  storage : Array[T],
  value : T,
) -> Unit raise ParseStop {
  self.reserve_scratch(1)
  storage.push(value)
}

///|
/// Preflight the live delta before allocating or initializing hash slots.
fn[T] Context::scratch_resize(
  self : Context,
  storage : Array[T],
  length : Int32,
  value : T,
) -> Unit raise ParseStop {
  self.reserve_scratch(length - storage.length())
  storage.resize(length, value)
}

///|
/// Keep cached lookahead free while charging actual repeated scans beyond source credit.
fn Context::lookahead(self : Context) -> @lexer.Token raise ParseStop {
  let token = self.scanner.peek()
  self.speculative_bytes()
  token
}

///|
/// Charge a token and trivia extent in a lexer-only speculative transaction.
fn Context::next_probe(self : Context) -> @lexer.Token raise ParseStop {
  let token = self.scanner.next()
  self.speculative_bytes()
  token
}

///|
/// Prepaid source bytes cover the first pass; monotonic actual scans consume any excess.
fn Context::speculative_bytes(self : Context) -> Unit raise ParseStop {
  let scanned = self.scanner.scanned_bytes()
  let credit = self.scanner.source().length().to_uint64()
  if scanned <= credit {
    return
  }
  let excess = scanned - credit
  let pending = excess - self.lexical_accounted
  if pending == 0UL {
    return
  }
  if pending > 0x7fffffffUL {
    raise WorkLimit
  }
  self.charge(pending.to_int())
  self.lexical_accounted = excess
}
