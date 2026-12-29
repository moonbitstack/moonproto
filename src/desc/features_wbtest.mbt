///|
test "edition 2023 and 2024 defaults and validation" {
  match edition_defaults("2023") {
    Some(f) => {
      assert_eq(f.field_presence, 1)
      assert_eq(f.enum_type, 1)
      assert_eq(f.repeated_field_encoding, 1)
      assert_eq(f.message_encoding, 1)
      assert_eq(f.utf8_validation, 1)
      assert_eq(f.json_format, 1)
      f.validate(edition="2023")
    }
    None => fail("expected 2023 defaults")
  }
  match edition_defaults("2024") {
    Some(f) => f.validate(edition="2024")
    None => fail("expected 2024 defaults")
  }
  assert_true(edition_defaults("2099") is None)
  let bad : Features = { ..features_2024, utf8_validation: 2, json_format: 1, }
  let rejected = try {
    bad.validate(edition="2024")
    false
  } catch {
    Refused::Syntax(_) => true
    _ => false
  }
  assert_true(rejected)
}
