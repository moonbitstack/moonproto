///|
test "Limits resolves Preset < Options < Flat via moonknob" {
  let preset = Limits::strict()
  let opts : Limits = { max_depth: 32, max_size: 1024, discard_unknown: false, }
  let resolved = Limits::resolve(preset~, options=opts, max_depth=16)
  assert_eq(resolved.max_depth, 16)
  assert_eq(resolved.max_size, 1024)
  assert_eq(resolved.discard_unknown, false)
  let wire = resolved.to_wire()
  assert_eq(wire.depth, 16)
  assert_eq(wire.size, 1024)
}

///|
test "Limits checks classify Exceeded vs Refused" {
  let lim = Limits::strict()
  let depth_err = try {
    lim.check_depth(65)
    None
  } catch {
    e => Some(e)
  }
  match depth_err {
    Some(e) => assert_eq(e.error_class(), Exceeded)
    None => fail("expected DepthExceeded")
  }
  let size_err = try {
    lim.check_size(lim.max_size + 1)
    None
  } catch {
    e => Some(e)
  }
  match size_err {
    Some(e) => assert_eq(e.error_class(), Exceeded)
    None => fail("expected SizeExceeded")
  }
  let neg_err = try {
    lim.check_size(-1)
    None
  } catch {
    e => Some(e)
  }
  match neg_err {
    Some(e) => assert_eq(e.error_class(), Refused)
    None => fail("expected Malformed")
  }
}
