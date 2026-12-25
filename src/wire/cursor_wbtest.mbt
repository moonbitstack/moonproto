///|
test "cursor round-trips tagged scalars, packed runs, and nested messages" {
  let nested = Writer::new()
  nested.string_(1, "hi")
  let packed = Writer::new()
  packed.write_varint(1UL)
  packed.write_varint(300UL)
  packed.write_fixed32(0x12345678U)
  packed.write_fixed64(0x0102030405060708UL)
  let w = Writer::new()
  w.int32(1, -7)
  w.int64(2, -123456789012L)
  w.uint32(3, 42U)
  w.uint64(4, 9999999999UL)
  w.sint32(5, -19)
  w.sint64(6, -1234567890L)
  w.fixed32(7, 0xCAFEBABEU)
  w.fixed64(8, 0xDEADBEEFCAFEBABEUL)
  w.double_(9, 3.25)
  w.float_(10, 1.5)
  w.bool_(11, true)
  w.string_(12, "moonproto")
  w.bytes_(13, b"\x01\x02\x03")
  w.enum_(14, 2)
  w.message_(15, nested.to_bytes())
  w.bytes_(16, packed.to_bytes())

  let r = Reader::new(w.to_bytes())
  let seen : Array[Int32] = []
  while !r.eof() {
    let (field, wt) = r.read_tag()
    seen.push(field)
    match field {
      1 => assert_eq(r.read_int32(), -7)
      2 => assert_eq(r.read_int64(), -123456789012L)
      3 => assert_eq(r.read_uint32(), 42U)
      4 => assert_eq(r.read_uint64(), 9999999999UL)
      5 => assert_eq(r.read_sint32(), -19)
      6 => assert_eq(r.read_sint64(), -1234567890L)
      7 => assert_eq(r.read_fixed32(), 0xCAFEBABEU)
      8 => assert_eq(r.read_fixed64(), 0xDEADBEEFCAFEBABEUL)
      9 => assert_eq(r.read_fixed64().reinterpret_as_double(), 3.25)
      10 => assert_eq(Float::reinterpret_from_uint(r.read_fixed32()), 1.5)
      11 => assert_eq(r.read_bool(), true)
      12 => assert_eq(r.read_string(), "moonproto")
      13 => assert_eq(r.read_bytes(), b"\x01\x02\x03")
      14 => assert_eq(r.read_int32(), 2)
      15 => {
        let sub = Reader::new(r.read_len_delim())
        let (sub_field, sub_wt) = sub.read_tag()
        assert_eq(sub_field, 1)
        assert_eq(sub_wt == LengthDelimited, true)
        assert_eq(sub.read_string(), "hi")
        assert_eq(sub.eof(), true)
      }
      16 => {
        let pr = Reader::new(r.read_len_delim())
        assert_eq(pr.read_varint(), 1UL)
        assert_eq(pr.read_varint(), 300UL)
        assert_eq(pr.read_fixed32(), 0x12345678U)
        assert_eq(pr.read_fixed64(), 0x0102030405060708UL)
        assert_eq(pr.eof(), true)
      }
      _ => r.skip(wt)
    }
  }
  assert_eq(seen, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16])
}

///|
test "cursor skip handles unknown varint, fixed, length-delimited, and group fields" {
  let buf = @buffer.Buffer()
  append_tag(buf, 1, Varint)
  append_varint(buf, 123UL)
  append_tag(buf, 2, Fixed64)
  append_fixed64(buf, 99UL)
  append_tag(buf, 3, LengthDelimited)
  append_string(buf, "skip-me")
  append_tag(buf, 4, Fixed32)
  append_fixed32(buf, 7U)
  let group = Writer::new()
  group.string_(1, "inside")
  append_group(buf, 5, group.to_bytes()[:])
  append_tag(buf, 6, Varint)
  append_varint(buf, 42UL)

  let r = Reader::new(buf.to_bytes())
  let mut got = 0UL
  while !r.eof() {
    let (field, wt) = r.read_tag()
    if field == 6 {
      got = r.read_varint()
    } else {
      r.skip(wt)
    }
  }
  assert_eq(got, 42UL)
}

///|
test "cursor skip rejects stray EndGroup tag" {
  let buf = @buffer.Buffer()
  append_tag(buf, 7, EndGroup)
  let r = Reader::new(buf.to_bytes())
  let (_, wt) = r.read_tag()
  let mut refused = false
  r.skip(wt) catch {
    Refused::WireType(_, _) => refused = true
    _ => ()
  }
  assert_eq(refused, true)
}
