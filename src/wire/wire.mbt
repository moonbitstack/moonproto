// Field numbers are the 29-bit integers a tag carries.

///|
pub type FieldNumber = Int32

///|
/// The five wire types a tag's low three bits select. The two group types are
/// deprecated but still appear in proto2 messages, so they are decoded rather
/// than rejected.
#derive(Eq, @debug.Debug)
pub(all) enum WireType {
  Varint
  Fixed64
  LengthDelimited
  StartGroup
  EndGroup
  Fixed32
}

///|
/// The tag's low three bits.
pub extend WireType with Eq::{equal, not_equal}

///|
/// The tag's low three bits.
pub fn WireType::code(self : WireType) -> Int32 {
  match self {
    Varint => 0
    Fixed64 => 1
    LengthDelimited => 2
    StartGroup => 3
    EndGroup => 4
    Fixed32 => 5
  }
}

///|
/// The wire type for a tag's low three bits, or `None` when the value is not a
/// wire type at all.
pub fn WireType::of(code : Int32) -> WireType? {
  match code {
    0 => Some(Varint)
    1 => Some(Fixed64)
    2 => Some(LengthDelimited)
    3 => Some(StartGroup)
    4 => Some(EndGroup)
    5 => Some(Fixed32)
    _ => None
  }
}

///|
/// A wire-format refusal. The offset is where the reader stopped, `got` is what
/// it saw and `want` is what the format required.
pub(all) suberror Refused {
  /// The buffer ended at `at` before the value was complete.
  Incomplete(Int32)
  /// The bytes at `at` are not a valid encoding; `got` and `want` state why.
  Malformed(Int32, Int32, Int32)
  /// A varint at `at` needs more than ten octets.
  Overflow(Int32)
  /// The field number decoded at `at` is outside the valid range.
  FieldNumber(Int32, Int32)
  /// The three-bit wire type at `at` is not one of the five.
  WireType(Int32, Int32)
  /// Nesting reached `limit`.
  Recursion(Int32)
}

///|
pub impl Show for Refused with fn output(self, logger) {
  match self {
    Incomplete(at) => logger.write_string("incomplete at " + at.to_string())
    Malformed(at, got, want) =>
      logger.write_string(
        "malformed at " +
        at.to_string() +
        ": got " +
        got.to_string() +
        ", want " +
        want.to_string(),
      )
    Overflow(at) => logger.write_string("varint overflow at " + at.to_string())
    FieldNumber(at, got) =>
      logger.write_string(
        "field number " + got.to_string() + " at " + at.to_string(),
      )
    WireType(at, got) =>
      logger.write_string(
        "wire type " + got.to_string() + " at " + at.to_string(),
      )
    Recursion(limit) =>
      logger.write_string("recursion limit " + limit.to_string())
  }
}

///|
pub extend Refused with Show::{to_string, output}

///|
/// The depth and byte ceiling a reader applies to one message.
pub(all) struct Limits {
  depth : Int32
  size : Int32
}

///|
/// The defaults: ten thousand levels of nesting, and no practical byte ceiling.
pub let limits : Limits = { depth: 10000, size: 0x7FFF_FFFF, }

///|
/// The largest field number the format allows.
pub let max_field_number : Int32 = 0x1FFF_FFFF

///|
/// The offset of the first byte past `count` bytes starting at `at`, refusing
/// when the buffer is shorter.
fn need(at : Int32, count : Int32, limit : Int32) -> Int32 raise Refused {
  if at < 0 || count < 0 || at > limit || count > limit - at {
    raise Incomplete(at)
  }
  at + count
}

///|
/// The smaller of two bounds.
fn min_int(a : Int32, b : Int32) -> Int32 {
  if a < b {
    a
  } else {
    b
  }
}

///|
/// The number of octets a varint occupies.
pub fn size_varint(value : UInt64) -> Int32 {
  @leb128.size(value)
}

///|
/// The number of octets a tag occupies.
pub fn size_tag(number : FieldNumber) -> Int32 {
  size_varint((number.to_uint64() << 3) | 0UL)
}

///|
/// The number of octets a length-delimited body occupies, prefix included.
pub fn size_bytes(length : Int32) -> Int32 {
  size_varint(length.to_uint64()) + length
}

///|
/// The number of octets a group occupies, both tags included.
pub fn size_group(number : FieldNumber, body : Int32) -> Int32 {
  size_tag(number) + body + size_tag(number)
}

///|
/// Map a signed integer to an unsigned one that stays short for small
/// magnitudes: `(n << 1) ^ (n >> 63)`.
pub fn encode_zigzag(value : Int64) -> UInt64 {
  @leb128.zigzag(value)
}

///|
/// The inverse of `encode_zigzag`.
pub fn decode_zigzag(value : UInt64) -> Int64 {
  @leb128.unzigzag(value)
}

///|
/// `true` is one, `false` is zero.
pub fn encode_bool(value : Bool) -> UInt64 {
  if value {
    1UL
  } else {
    0UL
  }
}

///|
/// Any non-zero varint is `true`.
pub fn decode_bool(value : UInt64) -> Bool {
  value != 0UL
}

///|
/// A tag as one integer.
pub fn encode_tag(number : FieldNumber, wire : WireType) -> UInt64 {
  (number.to_uint64() << 3) | wire.code().to_uint64()
}

///|
/// Split a tag into its number and wire type.
pub fn decode_tag(tag : UInt64) -> (FieldNumber, WireType) raise Refused {
  if tag > 0xFFFF_FFFFUL {
    raise Malformed(0, tag.to_int(), 0)
  }
  let number = (tag >> 3).to_int()
  let code = (tag & 7UL).to_int()
  if number < 1 || number > max_field_number {
    raise FieldNumber(0, number)
  }
  match WireType::of(code) {
    Some(wire) => (number, wire)
    None => raise WireType(0, code)
  }
}
