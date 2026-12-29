///|
/// Clamp a protobuf message recursion limit to `[0, 100]`.
pub fn clamp_recursion_depth(
  depth : Int32,
) -> Int32 where {
  proof_ensure: r => valid_recursion_depth(r),
} {
  if depth < 0 {
    0
  } else if depth > 100 {
    100
  } else {
    depth
  }
}

///|
/// Compute the remaining wire bytes from `pos` to `len`.
pub fn remaining_wire_bytes(
  pos : Int32,
  len : Int32,
) -> Int32 where {
  proof_require: pos >= 0 && len >= 0 && pos <= len,
  proof_ensure: r => r >= 0 && pos + r == len,
} {
  len - pos
}

///|
/// Verify that a protobuf field number lies in `[1, 536870911]`.
pub fn valid_field_number(
  num : Int32,
) -> Bool where {
  proof_require: num >= 1 && num <= 536870911,
  proof_ensure: r => r,
} {
  num >= 1 && num <= 536870911
}

///|
/// Verify that packing a 29-bit field number with a 3-bit wire type preserves
/// the exact field number upon unpacking (`(num * 8 + wire) / 8 == num`).
pub fn tag_roundtrip_number(
  num : Int64,
  wire : Int64,
) -> Int64 where {
  proof_require: valid_field_num64(num) && valid_wire_code64(wire),
  proof_ensure: r => r == num,
} {
  let tag = num * 8L + wire
  tag / 8L
}

///|
/// Verify that packing a 29-bit field number with a 3-bit wire type preserves
/// the exact wire type code upon unpacking (`(num * 8 + wire) % 8 == wire`).
pub fn tag_roundtrip_wire_type(
  num : Int64,
  wire : Int64,
) -> Int64 where {
  proof_require: valid_field_num64(num) && valid_wire_code64(wire),
  proof_ensure: r => r == wire,
} {
  let tag = num * 8L + wire
  tag % 8L
}

///|
/// Verify ZigZag encoding maps every non-negative signed value in range to
/// `2 * n` (even non-negative integer).
pub fn zigzag_encode_nonneg(
  n : Int32,
) -> Int32 where {
  proof_require: n >= 0 && n <= 1000000000,
  proof_ensure: r => r == n * 2 && r >= 0 && r % 2 == 0,
} {
  n * 2
}

///|
/// Verify ZigZag encode followed by decode is an exact bijection on bounded
/// signed 32-bit integers.
pub fn zigzag_roundtrip(
  n : Int32,
) -> Int32 where {
  proof_require: n >= -1000000000 && n <= 1000000000,
  proof_ensure: r => r == n,
} {
  let enc = if n >= 0 { n * 2 } else { -(n * 2) - 1 }
  if enc % 2 == 0 {
    enc / 2
  } else {
    -((enc + 1) / 2)
  }
}

///|
/// Verify Protobuf Editions feature merge: child wins when non-zero, else
/// parent is inherited unchanged.
pub fn edition_feature_merge(
  parent : Int32,
  child : Int32,
) -> Int32 where {
  proof_require: parent >= 0 && parent <= 3 && child >= 0 && child <= 3,
  proof_ensure: r => (child != 0 && r == child) || (child == 0 && r == parent),
} {
  if child != 0 {
    child
  } else {
    parent
  }
}
