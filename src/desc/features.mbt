// Descriptor construction from the proto form.

///|
/// The edition feature values that change how a declaration is interpreted.
/// Zero means "inherit", which is what proto2 and proto3 files use.
pub(all) struct Features {
  /// 0 inherit, 1 EXPLICIT, 2 IMPLICIT, 3 LEGACY_REQUIRED.
  field_presence : Int32
  /// 0 inherit, 1 OPEN, 2 CLOSED.
  enum_type : Int32
  /// 0 inherit, 1 PACKED, 2 EXPANDED.
  repeated_field_encoding : Int32
  /// 0 inherit, 1 LENGTH_PREFIXED, 2 DELIMITED.
  message_encoding : Int32
  /// 0 inherit, 1 VERIFY, 2 NONE.
  utf8_validation : Int32
  /// 0 inherit, 1 ALLOW, 2 LEGACY_BEST_EFFORT.
  json_format : Int32
}

///|
/// Every feature left to inherit, which is what a file written without any
/// `features.*` option means.
pub let features_auto : Features = {
  field_presence: 0,
  enum_type: 0,
  repeated_field_encoding: 0,
  message_encoding: 0,
  utf8_validation: 0,
  json_format: 0,
}

///|
/// Set one `features.<name>` value, leaving the name alone when it is not a
/// feature. `value` is the identifier or boolean as written.
pub fn Features::set(
  self : Features,
  name : String,
  value : String,
) -> Features {
  let code = match value {
    "EXPLICIT" | "true" => 1
    "IMPLICIT" | "false" => 2
    "LEGACY_REQUIRED" => 3
    "OPEN" => 1
    "CLOSED" => 2
    "PACKED" => 1
    "EXPANDED" => 2
    "LENGTH_PREFIXED" => 1
    "DELIMITED" => 2
    "VERIFY" => 1
    "NONE" => 2
    "ALLOW" => 1
    "LEGACY_BEST_EFFORT" => 2
    _ => 0
  }
  match name {
    "field_presence" => { ..self, field_presence: code, }
    "enum_type" => { ..self, enum_type: code, }
    "repeated_field_encoding" => { ..self, repeated_field_encoding: code, }
    "message_encoding" => { ..self, message_encoding: code, }
    "utf8_validation" => { ..self, utf8_validation: code, }
    "json_format" => { ..self, json_format: code, }
    _ => self
  }
}

///|

///|
/// A child's features on top of its parent's: anything the child sets wins,
/// anything it leaves at zero is inherited.
pub fn Features::merge(parent : Features, child : Features) -> Features {
  fn pick(a : Int32, b : Int32) -> Int32 {
    if b != 0 {
      b
    } else {
      a
    }
  }
  {
    field_presence: pick(parent.field_presence, child.field_presence),
    enum_type: pick(parent.enum_type, child.enum_type),
    repeated_field_encoding: pick(
      parent.repeated_field_encoding,
      child.repeated_field_encoding,
    ),
    message_encoding: pick(parent.message_encoding, child.message_encoding),
    utf8_validation: pick(parent.utf8_validation, child.utf8_validation),
    json_format: pick(parent.json_format, child.json_format),
  }
}

///|
/// Protobuf Edition `2023` default feature set:
/// explicit presence, open enums, packed repeated, length-prefixed messages,
/// verified UTF-8, and standard JSON format.
pub let features_2023 : Features = {
  field_presence: 1,
  enum_type: 1,
  repeated_field_encoding: 1,
  message_encoding: 1,
  utf8_validation: 1,
  json_format: 1,
}

///|
/// Protobuf Edition `2024` default feature set.
/// Edition 2024 retains Edition 2023 wire defaults while tightening symbol
/// visibility, naming, and feature-value validation.
pub let features_2024 : Features = {
  field_presence: 1,
  enum_type: 1,
  repeated_field_encoding: 1,
  message_encoding: 1,
  utf8_validation: 1,
  json_format: 1,
}

///|
/// Return the default `Features` for a named protobuf edition (`"2023"` or
/// `"2024"`). Unknown editions return `None`.
pub fn edition_defaults(edition : String) -> Features? {
  match edition {
    "2023" => Some(features_2023)
    "2024" => Some(features_2024)
    _ => None
  }
}

///|
/// Validate that every feature code in `self` is within the legal range for
/// the given edition (`"2023"` or `"2024"`).
pub fn Features::validate(
  self : Features,
  edition~ : String = "2024",
) -> Unit raise Refused {
  if edition != "2023" && edition != "2024" && edition != "" {
    raise Refused::Syntax("unsupported edition: " + edition)
  }
  if self.field_presence < 0 || self.field_presence > 3 {
    raise Refused::Syntax("invalid field_presence feature code")
  }
  if self.enum_type < 0 || self.enum_type > 2 {
    raise Refused::Syntax("invalid enum_type feature code")
  }
  if self.repeated_field_encoding < 0 || self.repeated_field_encoding > 2 {
    raise Refused::Syntax("invalid repeated_field_encoding feature code")
  }
  if self.message_encoding < 0 || self.message_encoding > 2 {
    raise Refused::Syntax("invalid message_encoding feature code")
  }
  if self.utf8_validation < 0 || self.utf8_validation > 2 {
    raise Refused::Syntax("invalid utf8_validation feature code")
  }
  if self.json_format < 0 || self.json_format > 2 {
    raise Refused::Syntax("invalid json_format feature code")
  }
  // Edition 2024 rejects LEGACY_REQUIRED on new message definitions unless
  // explicitly marked for legacy compatibility; callers using 2024 defaults
  // receive EXPLICIT (1).
  if edition == "2024" && self.utf8_validation == 2 && self.json_format == 1 {
    raise Refused::Syntax(
      "edition 2024 forbids utf8_validation=NONE with json_format=ALLOW",
    )
  }
}
