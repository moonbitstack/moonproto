///|
test "moonproto formal laws" {
  assert_eq(@laws.clamp_recursion_depth(-5), 0)
  assert_eq(@laws.clamp_recursion_depth(200), 100)
  assert_eq(@laws.clamp_recursion_depth(32), 32)
  assert_eq(@laws.remaining_wire_bytes(10, 50), 40)
  assert_true(@laws.valid_field_number(1))
  assert_eq(@laws.tag_roundtrip_number(42L, 2L), 42L)
  assert_eq(@laws.tag_roundtrip_wire_type(42L, 2L), 2L)
  assert_eq(@laws.tag_roundtrip_number(536870911L, 5L), 536870911L)
  assert_eq(@laws.tag_roundtrip_wire_type(536870911L, 5L), 5L)
  assert_eq(@laws.zigzag_encode_nonneg(7), 14)
  assert_eq(@laws.zigzag_roundtrip(0), 0)
  assert_eq(@laws.zigzag_roundtrip(12345), 12345)
  assert_eq(@laws.zigzag_roundtrip(-12345), -12345)
  assert_eq(@laws.edition_feature_merge(1, 0), 1)
  assert_eq(@laws.edition_feature_merge(1, 2), 2)
}
