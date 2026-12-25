///|
/// Stateful encoder over the protobuf wire format. Writes tagged fields and
/// raw packed scalar elements into an internal buffer.
struct Writer {
  buf : @buffer.Buffer
}

///|
/// Create an empty wire writer.
pub fn Writer::new() -> Writer {
  { buf: @buffer.Buffer(), }
}

///|
/// Return the encoded bytes accumulated in this writer.
pub fn Writer::to_bytes(self : Writer) -> Bytes {
  self.buf.to_bytes()
}

///|
/// Append an untagged base-128 varint (used for packed repeated fields).
pub fn Writer::write_varint(self : Writer, value : UInt64) -> Unit {
  append_varint(self.buf, value)
}

///|
/// Append an untagged little-endian 32-bit value (used for packed repeated fields).
pub fn Writer::write_fixed32(self : Writer, value : UInt32) -> Unit {
  append_fixed32(self.buf, value)
}

///|
/// Append an untagged little-endian 64-bit value (used for packed repeated fields).
pub fn Writer::write_fixed64(self : Writer, value : UInt64) -> Unit {
  append_fixed64(self.buf, value)
}

///|
/// Write a tagged `int32` field as a varint.
pub fn Writer::int32(self : Writer, field : Int32, value : Int32) -> Unit {
  append_tag(self.buf, field, WireType::Varint)
  append_varint(self.buf, value.to_int64().reinterpret_as_uint64())
}

///|
/// Write a tagged `int64` field as a varint.
pub fn Writer::int64(self : Writer, field : Int32, value : Int64) -> Unit {
  append_tag(self.buf, field, WireType::Varint)
  append_varint(self.buf, value.reinterpret_as_uint64())
}

///|
/// Write a tagged `uint32` field as a varint.
pub fn Writer::uint32(self : Writer, field : Int32, value : UInt32) -> Unit {
  append_tag(self.buf, field, WireType::Varint)
  append_varint(self.buf, value.to_uint64())
}

///|
/// Write a tagged `uint64` field as a varint.
pub fn Writer::uint64(self : Writer, field : Int32, value : UInt64) -> Unit {
  append_tag(self.buf, field, WireType::Varint)
  append_varint(self.buf, value)
}

///|
/// Write a tagged zig-zag encoded `sint32` field.
pub fn Writer::sint32(self : Writer, field : Int32, value : Int32) -> Unit {
  append_tag(self.buf, field, WireType::Varint)
  append_varint(self.buf, encode_zigzag(value.to_int64()))
}

///|
/// Write a tagged zig-zag encoded `sint64` field.
pub fn Writer::sint64(self : Writer, field : Int32, value : Int64) -> Unit {
  append_tag(self.buf, field, WireType::Varint)
  append_varint(self.buf, encode_zigzag(value))
}

///|
/// Write a tagged `fixed32` field.
pub fn Writer::fixed32(self : Writer, field : Int32, value : UInt32) -> Unit {
  append_tag(self.buf, field, WireType::Fixed32)
  append_fixed32(self.buf, value)
}

///|
/// Write a tagged `fixed64` field.
pub fn Writer::fixed64(self : Writer, field : Int32, value : UInt64) -> Unit {
  append_tag(self.buf, field, WireType::Fixed64)
  append_fixed64(self.buf, value)
}

///|
/// Write a tagged `double` field as IEEE-754 little-endian 64-bit bits.
pub fn Writer::double_(self : Writer, field : Int32, value : Double) -> Unit {
  self.fixed64(field, value.reinterpret_as_uint64())
}

///|
/// Write a tagged `float` field as IEEE-754 little-endian 32-bit bits.
pub fn Writer::float_(self : Writer, field : Int32, value : Float) -> Unit {
  self.fixed32(field, value.reinterpret_as_uint())
}

///|
/// Write a tagged `bool` field as a varint.
pub fn Writer::bool_(self : Writer, field : Int32, value : Bool) -> Unit {
  append_tag(self.buf, field, WireType::Varint)
  append_varint(self.buf, encode_bool(value))
}

///|
/// Write a tagged UTF-8 `string` field as a length-delimited payload.
pub fn Writer::string_(self : Writer, field : Int32, value : String) -> Unit {
  append_tag(self.buf, field, WireType::LengthDelimited)
  append_string(self.buf, value[:])
}

///|
/// Write a tagged `bytes` field as a length-delimited payload.
pub fn Writer::bytes_(self : Writer, field : Int32, value : Bytes) -> Unit {
  append_tag(self.buf, field, WireType::LengthDelimited)
  append_bytes(self.buf, value[:])
}

///|
/// Write a tagged enum field as a varint.
pub fn Writer::enum_(self : Writer, field : Int32, value : Int32) -> Unit {
  self.int32(field, value)
}

///|
/// Write a tagged embedded message payload as a length-delimited field.
pub fn Writer::message_(self : Writer, field : Int32, value : Bytes) -> Unit {
  self.bytes_(field, value)
}

///|
/// Stateful decoder over a protobuf wire byte buffer. Tracks position and the
/// most recently read field number so unknown deprecated groups can be skipped.
struct Reader {
  data : Bytes
  mut pos : Int32
  end : Int32
  mut last_field : Int32
}

///|
/// Create a wire reader positioned at the start of `data`.
pub fn Reader::new(data : Bytes) -> Reader {
  { data, pos: 0, end: data.length(), last_field: 0, }
}

///|
/// Return whether the reader has reached the end of its buffer.
pub fn Reader::eof(self : Reader) -> Bool {
  self.pos >= self.end
}

///|
/// Read the next `(field_number, wire_type)` tag and advance the cursor.
pub fn Reader::read_tag(self : Reader) -> (Int32, WireType) raise Refused {
  let (field, wire, next) = consume_tag(
    self.data[:],
    at=self.pos,
    limit=self.end,
  )
  self.pos = next
  self.last_field = field
  (field, wire)
}

///|
/// Read a base-128 unsigned varint and advance the cursor.
pub fn Reader::read_varint(self : Reader) -> UInt64 raise Refused {
  let (v, next) = consume_varint(self.data[:], at=self.pos, limit=self.end)
  self.pos = next
  v
}

///|
/// Read a varint-encoded `int32` value.
pub fn Reader::read_int32(self : Reader) -> Int32 raise Refused {
  self.read_varint().to_int()
}

///|
/// Read a varint-encoded `int64` value.
pub fn Reader::read_int64(self : Reader) -> Int64 raise Refused {
  self.read_varint().reinterpret_as_int64()
}

///|
/// Read a varint-encoded `uint32` value.
pub fn Reader::read_uint32(self : Reader) -> UInt32 raise Refused {
  self.read_varint().to_uint()
}

///|
/// Read a varint-encoded `uint64` value.
pub fn Reader::read_uint64(self : Reader) -> UInt64 raise Refused {
  self.read_varint()
}

///|
/// Read a zig-zag encoded `sint32` value.
pub fn Reader::read_sint32(self : Reader) -> Int32 raise Refused {
  decode_zigzag(self.read_varint() & 0xFFFFFFFFUL).to_int()
}

///|
/// Read a zig-zag encoded `sint64` value.
pub fn Reader::read_sint64(self : Reader) -> Int64 raise Refused {
  decode_zigzag(self.read_varint())
}

///|
/// Read a little-endian 32-bit fixed value.
pub fn Reader::read_fixed32(self : Reader) -> UInt32 raise Refused {
  let (v, next) = consume_fixed32(self.data[:], at=self.pos, limit=self.end)
  self.pos = next
  v
}

///|
/// Read a little-endian 64-bit fixed value.
pub fn Reader::read_fixed64(self : Reader) -> UInt64 raise Refused {
  let (v, next) = consume_fixed64(self.data[:], at=self.pos, limit=self.end)
  self.pos = next
  v
}

///|
/// Read a varint-encoded `bool` value.
pub fn Reader::read_bool(self : Reader) -> Bool raise Refused {
  decode_bool(self.read_varint())
}

///|
/// Read a length-delimited UTF-8 string value.
pub fn Reader::read_string(self : Reader) -> String raise Refused {
  let (v, next) = consume_string(self.data[:], at=self.pos, limit=self.end)
  self.pos = next
  v
}

///|
/// Read a length-delimited byte slice as an owned `Bytes` value.
pub fn Reader::read_bytes(self : Reader) -> Bytes raise Refused {
  let (v, next) = consume_bytes(self.data[:], at=self.pos, limit=self.end)
  self.pos = next
  v.to_owned()
}

///|
/// Read a length-delimited payload (alias of `read_bytes` for nested messages and packed runs).
pub fn Reader::read_len_delim(self : Reader) -> Bytes raise Refused {
  self.read_bytes()
}

///|
/// Skip an unknown field payload of the given `wire` type without allocating copies.
pub fn Reader::skip(self : Reader, wire : WireType) -> Unit raise Refused {
  match wire {
    Varint => ignore(self.read_varint())
    Fixed64 => {
      let (_, next) = consume_fixed64(self.data[:], at=self.pos, limit=self.end)
      self.pos = next
    }
    LengthDelimited => {
      let (_, next) = consume_bytes(self.data[:], at=self.pos, limit=self.end)
      self.pos = next
    }
    Fixed32 => {
      let (_, next) = consume_fixed32(self.data[:], at=self.pos, limit=self.end)
      self.pos = next
    }
    StartGroup => {
      let (_, next) = consume_group(
        self.data[:],
        self.last_field,
        at=self.pos,
        limit=self.end,
      )
      self.pos = next
    }
    EndGroup => raise Refused::WireType(self.pos, wire.code())
  }
}
