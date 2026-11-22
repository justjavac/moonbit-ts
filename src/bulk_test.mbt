///|
test "root native scanner bulk policy loads its public owner" {
  let bytes = Bytes::from_array(FixedArray::make(2048, b'a')[:])
  let source = @ts.SourceText(bytes, file_id=@ts.FileId::from_index(0).unwrap())
  let bulk : @ts.BulkPolicy = Simd
  let scanner = @ts.Scanner(source, bulk~)
  assert_eq(scanner.next().span.end, 2048)
  assert_eq(scanner.simd_prepared_bytes(), 2048)
}
