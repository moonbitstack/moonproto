///|
/// Append a base-128 varint: seven bits per octet, high bit set on every octet
/// but the last.
pub fn append_varint(buf : Buffer, value : UInt64) -> Unit {
  @leb128.write(buf, value)
}

///|
/// Append a tag, itself a varint of `(number << 3) | wire_type`.
pub fn append_tag(buf : Buffer, number : FieldNumber, wire : WireType) -> Unit {
  append_varint(buf, (number.to_uint64() << 3) | wire.code().to_uint64())
}

///|
/// Append a little-endian 32-bit value.
pub fn append_fixed32(buf : Buffer, value : UInt32) -> Unit {
  @fixed.write_u32(buf, value, order=@fixed.Little)
}

///|
/// Append a little-endian 64-bit value.
pub fn append_fixed64(buf : Buffer, value : UInt64) -> Unit {
  @fixed.write_u64(buf, value, order=@fixed.Little)
}

///|
/// Append a length-delimited body: a varint length then the bytes.
pub fn append_bytes(buf : Buffer, value : BytesView) -> Unit {
  append_varint(buf, value.length().to_uint64())
  buf.write_bytesview(value)
}

///|
/// Append a length-delimited string.
pub fn append_string(buf : Buffer, value : StringView) -> Unit {
  let bytes = @utf8.encode(value)
  append_varint(buf, bytes.length().to_uint64())
  buf.write_bytesview(bytes)
}

///|
/// Append a start tag, the body, and the matching end tag.
pub fn append_group(
  buf : Buffer,
  number : FieldNumber,
  body : BytesView,
) -> Unit {
  append_tag(buf, number, StartGroup)
  buf.write_bytesview(body)
  append_tag(buf, number, EndGroup)
}

///|
/// Read a varint, returning the value and the offset just past it.
pub fn consume_varint(
  b : BytesView,
  at~ : Int32 = 0,
  limit~ : Int32 = 0x7FFF_FFFF,
) -> (UInt64, Int32) raise Refused {
  let n = min_int(b.length(), limit)
  if at < 0 || at >= n {
    raise Incomplete(at)
  }
  let (value, used) = @leb128.decode(b[:n], at~) catch {
    @leb128.Truncated(_) => raise Incomplete(n)
    @leb128.Exceeded(_) => raise Overflow(at + 10)
  }
  if used == 10 && b[at + 9].to_uint64() > 1UL {
    raise Overflow(at + 9)
  }
  (value, at + used)
}

///|
/// Read a tag, returning the field number, the wire type, and the offset just
/// past it.
pub fn consume_tag(
  b : BytesView,
  at~ : Int32 = 0,
  limit~ : Int32 = 0x7FFF_FFFF,
) -> (FieldNumber, WireType, Int32) raise Refused {
  let (tag, next) = consume_varint(b, at~, limit~)
  // A tag is at most five octets: the largest field number fits in 29 bits.
  // A longer encoding of a small tag is not canonical and must be refused.
  if next - at > 5 || tag > 0xFFFF_FFFFUL {
    raise Malformed(at, tag.to_int(), 0)
  }
  let number = (tag >> 3).to_int()
  let code = (tag & 7UL).to_int()
  if number < 1 || number > max_field_number {
    raise FieldNumber(at, number)
  }
  match WireType::of(code) {
    Some(wire) => (number, wire, next)
    None => raise WireType(at, code)
  }
}

///|
/// Read a little-endian 32-bit value.
pub fn consume_fixed32(
  b : BytesView,
  at~ : Int32 = 0,
  limit~ : Int32 = 0x7FFF_FFFF,
) -> (UInt32, Int32) raise Refused {
  let next = need(at, 4, min_int(b.length(), limit))
  let value = @fixed.read_u32(b, at~, order=@fixed.Little).unwrap()
  (value, next)
}

///|
/// Read a little-endian 64-bit value.
pub fn consume_fixed64(
  b : BytesView,
  at~ : Int32 = 0,
  limit~ : Int32 = 0x7FFF_FFFF,
) -> (UInt64, Int32) raise Refused {
  let next = need(at, 8, min_int(b.length(), limit))
  let value = @fixed.read_u64(b, at~, order=@fixed.Little).unwrap()
  (value, next)
}

///|
/// Read a length-delimited body, returning a view of it and the offset just past
/// it.
pub fn consume_bytes(
  b : BytesView,
  at~ : Int32 = 0,
  limit~ : Int32 = 0x7FFF_FFFF,
) -> (BytesView, Int32) raise Refused {
  let cap = min_int(b.length(), limit)
  let (length, start) = consume_varint(b, at~, limit=cap)
  if length > 0x7FFF_FFFFUL {
    raise Malformed(at, length.to_int(), 0)
  }
  let count = length.to_int()
  let next = need(start, count, cap)
  (b.exact_view(start~, end=next), next)
}

///|
/// Read a length-delimited string, refusing invalid UTF-8 as the format
/// requires.
pub fn consume_string(
  b : BytesView,
  at~ : Int32 = 0,
  limit~ : Int32 = 0x7FFF_FFFF,
) -> (String, Int32) raise Refused {
  let (body, next) = consume_bytes(b, at~, limit~)
  let text = @utf8.decode(body) catch { _ => raise Malformed(at, 0, 0) }
  (text, next)
}

///|
/// Read a group body up to its matching end tag. The returned view excludes both
/// tags.
fn consume_group_body(
  b : BytesView,
  number : FieldNumber,
  at : Int32,
  limit : Int32,
  depth : Int32,
  limits : Limits,
) -> (BytesView, Int32) raise Refused {
  if depth >= limits.depth {
    raise Recursion(limits.depth)
  }
  let mut i = at
  while true {
    let (inner, wire, next) = consume_tag(b, at=i, limit~)
    if wire == EndGroup {
      if inner != number {
        raise Malformed(i, inner, number)
      }
      return (b.exact_view(start=at, end=i), next)
    }
    i = skip_value(b, inner, wire, next, limit, depth + 1, limits)
  }
  abort("unreachable")
}

///|
/// Skip one field whose tag has already been read.
fn skip_value(
  b : BytesView,
  number : FieldNumber,
  wire : WireType,
  at : Int32,
  limit : Int32,
  depth : Int32,
  limits : Limits,
) -> Int32 raise Refused {
  match wire {
    Varint => {
      let (_, next) = consume_varint(b, at~, limit~)
      next
    }
    Fixed64 => need(at, 8, min_int(b.length(), limit))
    LengthDelimited => {
      let (_, next) = consume_bytes(b, at~, limit~)
      next
    }
    StartGroup => {
      let (_, next) = consume_group_body(b, number, at, limit, depth, limits)
      next
    }
    // An end-group tag outside a matching group has nothing to close.
    EndGroup => raise Malformed(at, number, 0)
    Fixed32 => need(at, 4, min_int(b.length(), limit))
  }
}

///|
/// Skip one whole field, returning the offset just past it.
pub fn skip_field(
  b : BytesView,
  at~ : Int32 = 0,
  limit~ : Int32 = 0x7FFF_FFFF,
  limits~ : Limits = limits,
) -> Int32 raise Refused {
  let (number, wire, next) = consume_tag(b, at~, limit~)
  skip_value(b, number, wire, next, min_int(b.length(), limit), 0, limits)
}

///|
/// Read a group body after its start tag. `at` is the offset just past the
/// start tag; the returned view excludes both tags.
pub fn consume_group(
  b : BytesView,
  number : FieldNumber,
  at~ : Int32 = 0,
  limit~ : Int32 = 0x7FFF_FFFF,
  limits~ : Limits = limits,
) -> (BytesView, Int32) raise Refused {
  consume_group_body(b, number, at, min_int(b.length(), limit), 0, limits)
}
