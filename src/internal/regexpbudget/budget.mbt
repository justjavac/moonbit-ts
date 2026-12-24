///|
/// Budget stops remain distinct from grammar invalidity and argument misuse.
#derive(Debug, Eq)
pub(all) suberror BudgetStop {
  InvalidLimits
  WorkLimit
  DepthLimit
  CaptureLimit
  InvalidCharge
  InvalidLeave
}

///|
/// Inline immutable counters updated only after checked remaining-capacity tests.
#valtype
pub struct Budget {
  max_work : Int32
  used : Int32
  max_depth : Int32
  depth : Int32
  max_captures : Int32
  captures : Int32
  max_scratch : Int32
}

///|
/// Reject negative caller limits; zero remains a meaningful finite limit.
pub fn Budget::new(
  max_work : Int32,
  max_depth : Int32,
  max_captures : Int32,
  max_scratch~ : Int32 = 0x0fffffff,
) -> Budget raise BudgetStop {
  if max_work < 0 ||
    max_depth < 0 ||
    max_captures < 0 ||
    max_scratch < 0 ||
    max_scratch > 0x0fffffff {
    raise InvalidLimits
  }
  {
    max_work,
    used: 0,
    max_depth,
    depth: 0,
    max_captures,
    captures: 0,
    max_scratch,
  }
}

///|
/// Charge before work without overflowing Int32 or rolling back prior charges.
pub fn Budget::charge(self : Budget, amount : Int32) -> Budget raise BudgetStop {
  if amount < 0 {
    raise InvalidCharge
  }
  if amount > self.max_work - self.used {
    raise WorkLimit
  }
  { ..self, used: self.used + amount, }
}

///|
/// Check frame capacity and charge the successful stack push before changing depth.
pub fn Budget::enter(self : Budget) -> Budget raise BudgetStop {
  if self.depth >= self.max_depth {
    raise DepthLimit
  }
  let charged = self.charge(1)
  { ..charged, depth: self.depth + 1, }
}

///|
/// Charge a normal grammar pop; failure cleanup has separate unmetered disposal.
pub fn Budget::leave(self : Budget) -> Budget raise BudgetStop {
  if self.depth <= 0 {
    raise InvalidLeave
  }
  let charged = self.charge(1)
  { ..charged, depth: self.depth - 1, }
}

///|
/// Check capture capacity and charge registration before growing capture storage.
pub fn Budget::capture(self : Budget) -> Budget raise BudgetStop {
  if self.captures >= self.max_captures {
    raise CaptureLimit
  }
  let charged = self.charge(1)
  { ..charged, captures: self.captures + 1, }
}
