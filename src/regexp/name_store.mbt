///|
#valtype
priv struct Alternative {
  owner : Int32
  parent : Int32
  branch : Int32
  depth : Int32
}

///|
#valtype
priv struct NameEntry {
  start : Int32
  length : Int32
  next : Int32
  root : Int32
}

///|
#valtype
priv struct NamedCapture {
  path : Int32
  span : @source.Span
}

///|
#valtype
priv struct Partition {
  owner : Int32
  depth : Int32
  capture : Int32
}

///|
#valtype
priv struct ExclusiveSplit {
  owner : Int32
  depth : Int32
  left : Int32
  right : Int32
}

///|
#valtype
priv struct NamedReference {
  name : Int32
  span : @source.Span
}

///|
priv struct NameStore {
  scalars : Array[UInt32]
  entries : Array[NameEntry]
  buckets : Map[UInt64, Int32]
  alternatives : Array[Alternative]
  captures : Array[NamedCapture]
  partitions : Array[Partition]
  children : Map[UInt64, Int32]
  references : Array[NamedReference]
  scratch : Array[Int32]
}

///|
fn NameStore::new() -> NameStore {
  {
    scalars: [],
    entries: [],
    buckets: Map([]),
    alternatives: [{ owner: 0, parent: -1, branch: 0, depth: 0, }],
    captures: [],
    partitions: [],
    children: Map([]),
    references: [],
    scratch: [],
  }
}

///|
fn NameStore::storage_size(self : NameStore) -> Int32 {
  self.scalars.length() +
  self.entries.length() +
  self.buckets.length() +
  self.alternatives.length() +
  self.captures.length() +
  self.partitions.length() +
  self.children.length() +
  self.references.length() +
  self.scratch.length()
}

///|
fn NameStore::reserve(
  self : NameStore,
  engine : Engine,
  amount : Int32,
) -> Unit raise Halt {
  engine.storage_room(amount, self.storage_size())
}

///|
fn NameStore::intern(
  self : NameStore,
  engine : Engine,
  start : Int32,
  hash : UInt64,
) -> Int32 raise Halt {
  let length = self.scalars.length() - start
  let head = self.buckets.get(hash).unwrap_or(-1)
  for candidate = head; candidate >= 0; {
    engine.charge(1)
    let entry = self.entries[candidate]
    if entry.length == length {
      let mut equal = true
      for offset in 0..<length {
        engine.charge(1)
        if self.scalars[entry.start + offset] != self.scalars[start + offset] {
          equal = false
          break
        }
      }
      if equal {
        self.scalars.truncate(start)
        return candidate
      }
    }
    continue entry.next
  }
  engine.charge(1)
  self.reserve(engine, if head < 0 { 2 } else { 1 })
  let id = self.entries.length()
  self.entries.push({ start, length, next: head, root: -1, })
  self.buckets.set(hash, id)
  id
}

///|
fn NameStore::alternative(
  self : NameStore,
  engine : Engine,
  owner : Int32,
  parent : Int32,
  branch : Int32,
) -> Int32 raise Halt {
  engine.charge(1)
  self.reserve(engine, 1)
  let depth = if parent < 0 { 0 } else { self.alternatives[parent].depth + 1 }
  let id = self.alternatives.length()
  self.alternatives.push({ owner, parent, branch, depth, })
  id
}

///|
fn partition_key(node : Int32, branch : Int32) -> UInt64 {
  (node.to_uint64() << 32) | branch.to_uint64()
}

///|
fn NameStore::prepare_path(
  self : NameStore,
  engine : Engine,
  path : Int32,
) -> Int32 raise Halt {
  self.scratch.clear()
  for current = path; current >= 0; {
    engine.charge(1)
    self.reserve(engine, 1)
    self.scratch.push(current)
    continue self.alternatives[current].parent
  }
  self.alternatives[path].depth
}

///|
// The new path is in reusable reverse-depth scratch, so ancestor lookup is O(1).
fn NameStore::split(
  self : NameStore,
  engine : Engine,
  old_path : Int32,
  new_depth : Int32,
) -> ExclusiveSplit? raise Halt {
  let mut current = old_path
  while self.alternatives[current].depth > new_depth {
    engine.charge(1)
    current = self.alternatives[current].parent
  }
  for ;; {
    engine.charge(1)
    let old = self.alternatives[current]
    let next_id = self.scratch[new_depth - old.depth]
    let next = self.alternatives[next_id]
    if old.owner == next.owner && old.branch != next.branch {
      return Some({
        owner: old.owner,
        depth: old.depth,
        left: old.branch,
        right: next.branch,
      })
    }
    if current == next_id || old.parent < 0 {
      return None
    }
    current = old.parent
  }
}

///|
fn NameStore::insert(
  self : NameStore,
  engine : Engine,
  old_root : Int32,
  leaf : Int32,
  capture : Int32,
) -> Int32 raise Halt {
  let path = self.captures[capture].path
  let depth = self.prepare_path(engine, path)
  let mut current = old_root
  let mut parent_key : UInt64? = None
  for ;; {
    engine.charge(1)
    let node = self.partitions[current]
    if node.owner >= 0 && node.depth <= depth {
      let active = self.alternatives[self.scratch[depth - node.depth]]
      if active.owner == node.owner {
        let key = partition_key(current, active.branch)
        match self.children.get(key) {
          Some(child) => {
            parent_key = Some(key)
            current = child
            continue
          }
          None => {
            engine.charge(1)
            self.reserve(engine, 1)
            self.children.set(key, leaf)
            return old_root
          }
        }
      }
    }
    match self.split(engine, self.captures[node.capture].path, depth) {
      Some(split) => {
        engine.charge(3)
        self.reserve(engine, 3)
        let id = self.partitions.length()
        self.partitions.push({
          owner: split.owner,
          depth: split.depth,
          capture: node.capture,
        })
        self.children.set(partition_key(id, split.left), current)
        self.children.set(partition_key(id, split.right), leaf)
        match parent_key {
          None => return id
          Some(key) => {
            self.children.set(key, id)
            return old_root
          }
        }
      }
      None => {
        let span = self.captures[capture].span
        engine.stop(DuplicateName, span.start, span.end)
        abort("unreachable duplicate-name stop")
      }
    }
  }
}

///|
fn NameStore::register_capture(
  self : NameStore,
  engine : Engine,
  name : Int32,
  span : @source.Span,
  path : Int32,
) -> Unit raise Halt {
  engine.charge(2)
  self.reserve(engine, 2)
  let capture = self.captures.length()
  self.captures.push({ path, span, })
  let leaf = self.partitions.length()
  self.partitions.push({ owner: -1, depth: -1, capture, })
  let entry = self.entries[name]
  let root = if entry.root < 0 {
    leaf
  } else {
    self.insert(engine, entry.root, leaf, capture)
  }
  self.entries[name] = { ..entry, root, }
}

///|
fn NameStore::reference(
  self : NameStore,
  engine : Engine,
  name : Int32,
  span : @source.Span,
) -> Unit raise Halt {
  engine.charge(1)
  self.reserve(engine, 1)
  self.references.push({ name, span, })
}

///|
fn NameStore::finish(self : NameStore, engine : Engine) -> Unit raise Halt {
  for reference in self.references {
    engine.charge(1)
    if self.entries[reference.name].root < 0 {
      engine.stop(UnboundName, reference.span.start, reference.span.end)
    }
  }
}
