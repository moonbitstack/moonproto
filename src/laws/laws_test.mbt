///|
test "moonproto formal laws" {
  assert_eq(@laws.clamp_recursion_depth(-5), 0)
  assert_eq(@laws.clamp_recursion_depth(200), 100)
  assert_eq(@laws.clamp_recursion_depth(32), 32)
  assert_eq(@laws.remaining_wire_bytes(10, 50), 40)
  assert_true(@laws.valid_field_number(1))
}
