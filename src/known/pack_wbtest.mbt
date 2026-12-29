///|
test "Any pack, matches, and unpack_into round-trip" {
  let src = timestamp_from_nanos(1_700_000_000_123_456_789L)
  let packed = any_pack(src)
  assert_eq(packed.type_url, "type.googleapis.com/google.protobuf.Timestamp")
  let dst = @gp.Timestamp::new()
  assert_true(any_matches(packed, dst))
  any_unpack_into(packed, dst)
  assert_eq(timestamp_to_nanos(dst), 1_700_000_000_123_456_789L)
  let wrong = @gp.Duration::new()
  assert_false(any_matches(packed, wrong))
  let failed = try {
    any_unpack_into(packed, wrong)
    false
  } catch {
    PackError::TypeMismatch(..) => true
    _ => false
  }
  assert_true(failed)
}

///|
test "FieldMask normalize, union, intersect, subtract" {
  let a = @gp.FieldMask::new()
  a.paths.push("user.name")
  a.paths.push("user")
  a.paths.push("meta.id")
  a.paths.push("  ")
  let norm = mask_normalize(a)
  assert_eq(norm.paths, ["meta.id", "user"])
  // Idempotence
  assert_eq(mask_normalize(norm).paths, norm.paths)

  let b = @gp.FieldMask::new()
  b.paths.push("user.email")
  b.paths.push("tags")
  let u = mask_union(norm, b)
  assert_eq(u.paths, ["meta.id", "tags", "user"])
  let inter = mask_intersect(norm, b)
  assert_eq(inter.paths, ["user.email"])
  let diff = mask_subtract(u, norm)
  assert_eq(diff.paths, ["tags"])
}

///|
test "FieldMask merge_masked and prune preserve unselected fields" {
  let dst = @gp.Timestamp::new()
  dst.set_seconds(10L)
  dst.set_nanos(200)
  let src = @gp.Timestamp::new()
  src.set_seconds(99L)
  src.set_nanos(500)
  let mask = @gp.FieldMask::new()
  mask.paths.push("seconds")
  mask_merge(mask, dst, src)
  assert_eq(dst.seconds, 99L)
  assert_eq(dst.nanos, 200)
  mask_prune(mask, dst)
  assert_eq(dst.seconds, 99L)
  assert_eq(dst.nanos, 0)
}

///|
test "Duration nanos round-trip" {
  let d = duration_from_nanos(2_500_000_000L)
  assert_eq(d.seconds, 2L)
  assert_eq(d.nanos, 500_000_000)
  assert_eq(duration_to_nanos(d), 2_500_000_000L)
}
