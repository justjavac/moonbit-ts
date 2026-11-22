///|
#derive(ToJson)
struct Report {
  schema_version : Int32
  backend : String
  workload : String
  class : String
  run_bytes : Int32
  source_bytes : Int32
  copied_bytes_per_preparation : Int32
  measurements : Array[@support.Measurement]
}

///|
fn main raise {
  let args = @env.args()
  guard args[1:] is [name, length] else {
    abort("usage: scan_main <identifier|whitespace|string|comment> <run-bytes>")
  }
  let length = @string.parse_int(length)
  if length < 0 || length > 1_000_000 {
    abort("invalid run size")
  }
  let class : @scan.Class = match name {
    "identifier" => IdentifierContinue
    "whitespace" => HorizontalWhitespace
    "string" => DoubleQuotedString
    "comment" => LineComment
    _ => abort("invalid scan class")
  }
  let byte = if class == HorizontalWhitespace { b' ' } else { b'a' }
  let fixture = FixedArray::make(length + 1, byte)
  fixture[length] = if class == LineComment { b'\n' } else { b'"' }
  let source = Bytes::from_array(fixture[:])
  let prepared = source[:].to_fixedarray()
  let end = source.length()
  let scalar = @support.measure(
    "scalar-bytes",
    () => @scan.scalar_bytes(class, source, 0, end).unwrap().to_uint64(),
    value => value,
  ).unwrap()
  let fixed = @support.measure(
    "scalar-prepared",
    () => @scan.scalar_fixed(class, prepared, 0, end).unwrap().to_uint64(),
    value => value,
  ).unwrap()
  let vector = @support.measure(
    "simd-prepared",
    () => @scan.vector_fixed(class, prepared, 0, end).unwrap().to_uint64(),
    value => value,
  ).unwrap()
  let conversion = @support.measure(
    "prepare-simd-release",
    () => {
      let buffer = source[:].to_fixedarray()
      @scan.vector_fixed(class, buffer, 0, end).unwrap().to_uint64()
    },
    value => value,
  ).unwrap()
  let batch_scalar = @support.measure(
    "scalar-bytes-batch16",
    () => {
      let mut sum = 0UL
      for _ in 0..<16 {
        sum += @scan.scalar_bytes(class, source, 0, end).unwrap().to_uint64()
      }
      sum
    },
    value => value,
  ).unwrap()
  let batch_vector = @support.measure(
    "prepare-simd-batch16-release",
    () => {
      let buffer = source[:].to_fixedarray()
      let mut sum = 0UL
      for _ in 0..<16 {
        sum += @scan.vector_fixed(class, buffer, 0, end).unwrap().to_uint64()
      }
      sum
    },
    value => value,
  ).unwrap()
  let result : Report = {
    schema_version: 1,
    backend: "native",
    workload: "ascii-prefix-prototype-not-complete-lexer",
    class: name,
    run_bytes: length,
    source_bytes: end,
    copied_bytes_per_preparation: end,
    measurements: [
      scalar, fixed, vector, conversion, batch_scalar, batch_vector,
    ],
  }
  println(@json.to_json(result).stringify())
}
