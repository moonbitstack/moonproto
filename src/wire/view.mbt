///|
/// Zero-copy protobuf wire decoder over a `BytesView`. Slices returned by
/// `read_view`, `read_message_view` and `skip_view` alias the input buffer
/// without copying payload bytes.
pub struct ViewReader {
  data : BytesView
  mut pos : Int32
  end : Int32
  mut last_field : FieldNumber
  limits : Limits
}

///|
/// Create a zero-copy reader over `data`.
pub fn ViewReader::new(
  data : BytesView,
  limits~ : Limits = limits,
) -> ViewReader {
  { data, pos: 0, end: data.length(), last_field: 0, limits, }
}

///|
/// Return the current byte offset in the input view.
pub fn ViewReader::pos(self : ViewReader) -> Int32 {
  self.pos
}

///|
/// Return the number of unread bytes remaining.
pub fn ViewReader::remaining(self : ViewReader) -> Int32 {
  if self.pos >= self.end {
    0
  } else {
    self.end - self.pos
  }
}

///|
/// Return whether the reader has reached the end of its view.
pub fn ViewReader::eof(self : ViewReader) -> Bool {
  self.pos >= self.end
}

///|
/// Read the next `(field_number, wire_type)` tag and advance the cursor.
pub fn ViewReader::read_tag(
  self : ViewReader,
) -> (FieldNumber, WireType) raise Refused {
  let (field, wire, next) = consume_tag(self.data, at=self.pos, limit=self.end)
  self.pos = next
  self.last_field = field
  (field, wire)
}

///|
/// Read a base-128 unsigned varint and advance the cursor.
pub fn ViewReader::read_varint(self : ViewReader) -> UInt64 raise Refused {
  let (v, next) = consume_varint(self.data, at=self.pos, limit=self.end)
  self.pos = next
  v
}

///|
/// Read a varint-encoded `int32` value.
pub fn ViewReader::read_int32(self : ViewReader) -> Int32 raise Refused {
  self.read_varint().to_int()
}

///|
/// Read a varint-encoded `int64` value.
pub fn ViewReader::read_int64(self : ViewReader) -> Int64 raise Refused {
  self.read_varint().reinterpret_as_int64()
}

///|
/// Read a varint-encoded `uint32` value.
pub fn ViewReader::read_uint32(self : ViewReader) -> UInt32 raise Refused {
  self.read_varint().to_uint()
}

///|
/// Read a varint-encoded `uint64` value.
pub fn ViewReader::read_uint64(self : ViewReader) -> UInt64 raise Refused {
  self.read_varint()
}

///|
/// Read a zig-zag encoded `sint32` value.
pub fn ViewReader::read_sint32(self : ViewReader) -> Int32 raise Refused {
  decode_zigzag(self.read_varint() & 0xFFFFFFFFUL).to_int()
}

///|
/// Read a zig-zag encoded `sint64` value.
pub fn ViewReader::read_sint64(self : ViewReader) -> Int64 raise Refused {
  decode_zigzag(self.read_varint())
}

///|
/// Read a little-endian 32-bit fixed value.
pub fn ViewReader::read_fixed32(self : ViewReader) -> UInt32 raise Refused {
  let (v, next) = consume_fixed32(self.data, at=self.pos, limit=self.end)
  self.pos = next
  v
}

///|
/// Read a little-endian 64-bit fixed value.
pub fn ViewReader::read_fixed64(self : ViewReader) -> UInt64 raise Refused {
  let (v, next) = consume_fixed64(self.data, at=self.pos, limit=self.end)
  self.pos = next
  v
}

///|
/// Read a varint-encoded `bool` value.
pub fn ViewReader::read_bool(self : ViewReader) -> Bool raise Refused {
  decode_bool(self.read_varint())
}

///|
/// Read a length-delimited UTF-8 string value.
pub fn ViewReader::read_string(self : ViewReader) -> String raise Refused {
  let (v, next) = consume_string(self.data, at=self.pos, limit=self.end)
  self.pos = next
  v
}

///|
/// Read a length-delimited payload as a zero-copy `BytesView`.
pub fn ViewReader::read_view(self : ViewReader) -> BytesView raise Refused {
  let (v, next) = consume_bytes(self.data, at=self.pos, limit=self.end)
  self.pos = next
  v
}

///|
/// Read a length-delimited payload as a nested `ViewReader` without copying.
pub fn ViewReader::read_message_view(
  self : ViewReader,
) -> ViewReader raise Refused {
  let body = self.read_view()
  ViewReader::new(body, limits=self.limits)
}

///|
/// Read a length-delimited payload as an owned `Bytes` value.
pub fn ViewReader::read_bytes(self : ViewReader) -> Bytes raise Refused {
  self.read_view().to_owned()
}

///|
/// Skip an unknown field payload of the given `wire` type and return the raw
/// skipped slice (excluding the tag) without allocating copies.
pub fn ViewReader::skip_view(
  self : ViewReader,
  wire : WireType,
) -> BytesView raise Refused {
  let start = self.pos
  match wire {
    Varint => ignore(self.read_varint())
    Fixed64 => {
      let (_, next) = consume_fixed64(self.data, at=self.pos, limit=self.end)
      self.pos = next
    }
    LengthDelimited => ignore(self.read_view())
    Fixed32 => {
      let (_, next) = consume_fixed32(self.data, at=self.pos, limit=self.end)
      self.pos = next
    }
    StartGroup => {
      let (_, next) = consume_group(
        self.data,
        self.last_field,
        at=self.pos,
        limit=self.end,
        limits=self.limits,
      )
      self.pos = next
    }
    EndGroup => raise Refused::WireType(self.pos, wire.code())
  }
  self.data.exact_view(start~, end=self.pos)
}

///|
/// Skip an unknown field payload of the given `wire` type without allocating.
pub fn ViewReader::skip(
  self : ViewReader,
  wire : WireType,
) -> Unit raise Refused {
  ignore(self.skip_view(wire))
}

///|
/// Segmented wire decoder over an `&@moonvar/slice.ByteSource` for streaming
/// large messages without materializing the entire source up front.
pub struct SourceReader {
  source : &@slice.ByteSource
  mut pos : Int64
  end : Int64
  mut last_field : FieldNumber
  limits : Limits
}

///|
/// Create a `SourceReader` positioned at byte 0 of `source`.
pub fn SourceReader::new(
  source : &@slice.ByteSource,
  limits~ : Limits = limits,
) -> SourceReader {
  { source, pos: 0L, end: source.length(), last_field: 0, limits, }
}

///|
/// Return the current byte offset within the underlying source.
pub fn SourceReader::pos(self : SourceReader) -> Int64 {
  self.pos
}

///|
/// Return the number of unread bytes remaining.
pub fn SourceReader::remaining(self : SourceReader) -> Int64 {
  if self.pos >= self.end {
    0L
  } else {
    self.end - self.pos
  }
}

///|
/// Return whether the reader has reached the end of the source.
pub fn SourceReader::eof(self : SourceReader) -> Bool {
  self.pos >= self.end
}

///|
/// Read a single byte at `self.pos` and advance by one.
fn SourceReader::read_byte(self : SourceReader) -> Byte raise Refused {
  if self.pos >= self.end {
    raise Incomplete(self.pos.to_int())
  }
  let buf = @slice.MutByteSlice::alloc(1) catch {
    _ => raise Incomplete(self.pos.to_int())
  }
  let n = self.source.read_at(self.pos, buf) catch {
    _ => raise Incomplete(self.pos.to_int())
  }
  if n < 1 {
    raise Incomplete(self.pos.to_int())
  }
  self.pos += 1L
  buf[0]
}

///|
/// Read exactly `count` bytes starting at `self.pos` into an owned `Bytes`.
pub fn SourceReader::read_exact(
  self : SourceReader,
  count : Int32,
) -> Bytes raise Refused {
  if count < 0 {
    raise Malformed(self.pos.to_int(), count, 0)
  }
  if count.to_int64() > self.remaining() {
    raise Incomplete(self.pos.to_int())
  }
  if count > self.limits.size {
    raise Malformed(self.pos.to_int(), count, self.limits.size)
  }
  if count == 0 {
    return Bytes::make(0, b'\x00')
  }
  let out = @slice.read_bytes_at(self.source, self.pos, count) catch {
    _ => raise Incomplete(self.pos.to_int())
  }
  self.pos += count.to_int64()
  out
}

///|
/// Read a base-128 unsigned varint from the source.
pub fn SourceReader::read_varint(self : SourceReader) -> UInt64 raise Refused {
  let start = self.pos
  let mut value = 0UL
  let mut shift = 0
  for i = 0; i < 10; i = i + 1 {
    let b = self.read_byte().to_uint64()
    if i == 9 && b > 1UL {
      raise Overflow((start + 9L).to_int())
    }
    value = value | ((b & 0x7FUL) << shift)
    if (b & 0x80UL) == 0UL {
      return value
    }
    shift += 7
  }
  raise Overflow((start + 10L).to_int())
}

///|
/// Read the next `(field_number, wire_type)` tag from the source.
pub fn SourceReader::read_tag(
  self : SourceReader,
) -> (FieldNumber, WireType) raise Refused {
  let start = self.pos
  let tag = self.read_varint()
  if self.pos - start > 5L || tag > 0xFFFF_FFFFUL {
    raise Malformed(start.to_int(), tag.to_int(), 0)
  }
  let number = (tag >> 3).to_int()
  let code = (tag & 7UL).to_int()
  if number < 1 || number > max_field_number {
    raise FieldNumber(start.to_int(), number)
  }
  match WireType::of(code) {
    Some(wire) => {
      self.last_field = number
      (number, wire)
    }
    None => raise WireType(start.to_int(), code)
  }
}

///|
/// Read a little-endian 32-bit fixed value.
pub fn SourceReader::read_fixed32(self : SourceReader) -> UInt32 raise Refused {
  let raw = self.read_exact(4)
  let (v, _) = consume_fixed32(raw[:])
  v
}

///|
/// Read a little-endian 64-bit fixed value.
pub fn SourceReader::read_fixed64(self : SourceReader) -> UInt64 raise Refused {
  let raw = self.read_exact(8)
  let (v, _) = consume_fixed64(raw[:])
  v
}

///|
/// Read a length-delimited byte slice as an owned `Bytes` value.
pub fn SourceReader::read_bytes(self : SourceReader) -> Bytes raise Refused {
  let start = self.pos
  let length = self.read_varint()
  if length > 0x7FFF_FFFFUL {
    raise Malformed(start.to_int(), length.to_int(), 0)
  }
  self.read_exact(length.to_int())
}

///|
/// Read a length-delimited UTF-8 string value.
pub fn SourceReader::read_string(self : SourceReader) -> String raise Refused {
  let start = self.pos
  let raw = self.read_bytes()
  @utf8.decode(raw[:]) catch {
    _ => raise Malformed(start.to_int(), 0, 0)
  }
}
