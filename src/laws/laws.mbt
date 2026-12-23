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
