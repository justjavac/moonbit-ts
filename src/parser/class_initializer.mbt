///|
/// Scalar lexical-arguments restriction, inherited by arrows and class keys.
#derive(Eq)
priv enum ClassInitializer {
  None
  Field
  Static
}

///|
fn ClassInitializer::id(self : ClassInitializer) -> UInt32 {
  match self {
    None => 0U
    Field => 1U
    Static => 2U
  }
}
