///|
/// Isolated memory-probe owner retaining real native scanners and optional stores.
#warnings("-pub_struct_all_private")
pub struct Retained {
  priv fixture : Fixture
  priv bulk : @native.BulkPolicy
  priv tokens : Bool
  priv comments : @native.CommentPolicy
  priv capacity : Capacity
  priv mut outputs : Array[Output]
  priv mut stores : Array[@native.CookedStore]
}

///|
pub fn Retained::Retained(
  fixture : Fixture,
  bulk~ : @native.BulkPolicy = Scalar,
  tokens~ : Bool = false,
  comments~ : @native.CommentPolicy = Collect,
  capacity~ : Capacity = Dynamic,
) -> Retained {
  { fixture, bulk, tokens, comments, capacity, outputs: [], stores: [], }
}

///|
/// Construct retained scanner batches after the parent observes the input baseline.
pub fn Retained::load(
  self : Retained,
  count~ : Int32 = 32,
  decoded~ : Bool = false,
) -> Unit raise {
  for _ in 0..<count {
    self.outputs.push(
      run(
        self.fixture,
        bulk=self.bulk,
        tokens=self.tokens,
        comments=self.comments,
        capacity=self.capacity,
      ),
    )
    if decoded {
      let store = @native.CookedStore(self.fixture.source)
      ignore(decode(self.fixture, store))
      self.stores.push(store)
    }
  }
}

///|
/// Observe every retained table/value and its active source-local cache.
pub fn Retained::checksum(self : Retained) -> UInt64 raise {
  let mut sum = 0UL
  for output in self.outputs {
    verify(self.fixture, output, self.tokens, self.comments)
    sum += output.checksum
  }
  for store in self.stores {
    sum = sum * 16777619UL + decode(self.fixture, store)
  }
  sum
}

///|
/// Drop owning batch arrays, releasing all scanners and stores while keeping fixture input.
pub fn Retained::release(self : Retained) -> Unit {
  self.outputs = []
  self.stores = []
}
