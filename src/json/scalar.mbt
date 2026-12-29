///|
/// 64-bit integer. `decode` turns `preserve_number_repr` on.
fn numeric_text(value : @cjson.Json, name : String) -> String raise Refused {
  match value {
    @cjson.Json::Number(_, repr=Some(text)) => text
    @cjson.Json::Number(number, ..) => number.to_string()
    @cjson.Json::String(text) => text
    _ => raise BadValue(name)
  }
}

///|
/// A JSON number as a sign, an exact integer magnitude and a power of ten.
/// Protobuf accepts exponent notation in a quoted integer, so "1e5" is 100000
/// and "1.5e1" is 15. Magnitudes are accumulated in UInt64 with an explicit
/// overflow check, so out-of-range values are rejected instead of wrapping.
fn parse_decimal(text : StringView) -> (Bool, UInt64, Int32) raise Refused {
  let uint64_max = 0xFFFF_FFFF_FFFF_FFFFUL
  let mut i = 0
  let negative = text.length() > 0 && text[0] == '-'
  if negative {
    i = 1
  }
  let mut magnitude = 0UL
  let mut digits = 0
  while i < text.length() && text[i] >= '0' && text[i] <= '9' {
    let digit = (text[i].to_int() - 48).to_uint64()
    if magnitude > (uint64_max - digit) / 10UL {
      raise BadValue("number")
    }
    magnitude = magnitude * 10UL + digit
    digits = digits + 1
    i = i + 1
  }
  if digits == 0 {
    raise BadValue("number")
  }
  let mut scale = 0
  if i < text.length() && text[i] == '.' {
    i = i + 1
    while i < text.length() && text[i] >= '0' && text[i] <= '9' {
      let digit = (text[i].to_int() - 48).to_uint64()
      if magnitude > (uint64_max - digit) / 10UL {
        raise BadValue("number")
      }
      magnitude = magnitude * 10UL + digit
      scale = scale - 1
      i = i + 1
    }
  }
  if i < text.length() && (text[i] == 'e' || text[i] == 'E') {
    i = i + 1
    let mut exponent_negative = false
    if i < text.length() && (text[i] == '+' || text[i] == '-') {
      exponent_negative = text[i] == '-'
      i = i + 1
    }
    let mut exponent = 0
    let mut exponent_digits = 0
    while i < text.length() && text[i] >= '0' && text[i] <= '9' {
      exponent = exponent * 10 + text[i].to_int() - 48
      exponent_digits = exponent_digits + 1
      if exponent_digits > 6 {
        raise BadValue("number")
      }
      i = i + 1
    }
    if exponent_digits == 0 {
      raise BadValue("number")
    }
    let signed_exponent = if exponent_negative { -exponent } else { exponent }
    scale = scale + signed_exponent
  }
  if i != text.length() {
    raise BadValue("number")
  }
  (negative, magnitude, scale)
}

///|
/// Apply the decimal exponent, rejecting overflow and fractional results.
fn scale_decimal(
  magnitude : UInt64,
  scale : Int32,
  limit : UInt64,
) -> UInt64 raise Refused {
  let mut value = magnitude
  let mut remaining = scale
  while remaining > 0 {
    if value > limit / 10UL {
      raise BadValue("number")
    }
    value = value * 10UL
    remaining = remaining - 1
  }
  if remaining < -20 {
    raise BadValue("number")
  }
  while remaining < 0 {
    if value % 10UL != 0UL {
      raise BadValue("number")
    }
    value = value / 10UL
    remaining = remaining + 1
  }
  value
}

///|
fn parse_int64(text : StringView) -> Int64 raise Refused {
  let (negative, magnitude, scale) = parse_decimal(text)
  let limit : UInt64 = if negative {
    0x8000_0000_0000_0000UL
  } else {
    0x7FFF_FFFF_FFFF_FFFFUL
  }
  let value = scale_decimal(magnitude, scale, limit)
  if value > limit {
    raise BadValue("number")
  }
  if negative {
    if value == 0x8000_0000_0000_0000UL {
      0L - 0x7FFF_FFFF_FFFF_FFFFL - 1L
    } else {
      0L - value.reinterpret_as_int64()
    }
  } else {
    value.reinterpret_as_int64()
  }
}

///|
fn parse_uint64(text : StringView) -> UInt64 raise Refused {
  let (negative, magnitude, scale) = parse_decimal(text)
  if negative && magnitude != 0UL {
    raise BadValue("number")
  }
  scale_decimal(magnitude, scale, 0xFFFF_FFFF_FFFF_FFFFUL)
}

///|
fn int32_from_json(value : @cjson.Json, name : String) -> Int32 raise Refused {
  let number = parse_int64(numeric_text(value, name))
  if number < 0L - 2147483648L || number > 2147483647L {
    raise BadValue(name)
  }
  number.to_int()
}

///|
fn uint32_from_json(value : @cjson.Json, name : String) -> UInt32 raise Refused {
  let number = parse_uint64(numeric_text(value, name))
  if number > 0xFFFF_FFFFUL {
    raise BadValue(name)
  }
  number.to_uint()
}

///|
fn finite_number(number : Double, name : String) -> Double raise Refused {
  if number.is_inf() || number.is_nan() {
    raise BadValue(name)
  }
  number
}

///|
fn float_value(value : @cjson.Json, name : String) -> Double raise Refused {
  match value {
    @cjson.Json::Number(number, ..) => finite_number(number, name)
    @cjson.Json::String("NaN") => @double.not_a_number
    @cjson.Json::String("Infinity") => @double.infinity
    @cjson.Json::String("-Infinity") => @double.neg_infinity
    @cjson.Json::String(text) =>
      match
        (@moonjson.loads(text, flavor=reading_flavor) catch {
          _ => raise BadValue(name)
        }) {
        @cjson.Json::Number(number, ..) => finite_number(number, name)
        _ => raise BadValue(name)
      }
    _ => raise BadValue(name)
  }
}

///|
fn enum_from_json(
  field : @reflect.FieldDescriptor,
  value : @cjson.Json,
) -> @reflect.Value raise Refused {
  match value {
    @cjson.Json::Number(_, ..) =>
      @reflect.Enum(int32_from_json(value, field.name))
    @cjson.Json::String(name) =>
      match field.enum_type {
        Some(enum_name) =>
          match find_enum_desc(enum_name) {
            Some(desc) =>
              match desc.value_by_name(name) {
                Some(item) => @reflect.Enum(item.number)
                None => raise BadValue(field.name)
              }
            None => raise BadValue(field.name)
          }
        None => raise BadValue(field.name)
      }
    _ => raise BadValue(field.name)
  }
}

///|
fn string_to_map_key(
  text : String,
  field : @reflect.FieldDescriptor,
) -> @reflect.MapKey? raise Refused {
  match field.map_key_field {
    Some(key) =>
      match key.kind {
        @reflect.Bool =>
          if text == "true" {
            Some(@reflect.Bool(true))
          } else if text == "false" {
            Some(@reflect.Bool(false))
          } else {
            None
          }
        @reflect.Int32 | @reflect.Sint32 | @reflect.Sfixed32 =>
          Some(@reflect.Int32(parse_int64(text).to_int()))
        @reflect.Uint32 | @reflect.Fixed32 =>
          Some(@reflect.Uint32(parse_uint64(text).to_uint()))
        @reflect.Int64 | @reflect.Sint64 | @reflect.Sfixed64 =>
          Some(@reflect.Int64(parse_int64(text)))
        @reflect.Uint64 | @reflect.Fixed64 =>
          Some(@reflect.Uint64(parse_uint64(text)))
        @reflect.String => Some(@reflect.String(text))
        _ => None
      }
    None => None
  }
}

///|
fn wrapper_from_json(
  message : &@reflect.Message,
  value : @cjson.Json,
  opts : UnmarshalOptions,
) -> Unit raise Refused {
  match message.descriptor().field_by_number(1) {
    Some(field) => message.set(field, json_to_value(field, value, opts, 1))
    None => ()
  }
}

///|
fn set_number_field(
  message : &@reflect.Message,
  number : Int32,
  value : @reflect.Value,
) -> Unit {
  match message.descriptor().field_by_number(number) {
    Some(field) => message.set(field, value)
    None => ()
  }
}

///|
fn timestamp_from_json(
  message : &@reflect.Message,
  value : @cjson.Json,
) -> Unit raise Refused {
  let text = match value {
    @cjson.Json::String(text) => text
    _ => raise Syntax("expected a timestamp string")
  }
  let (seconds, nanos) = parse_timestamp(text)
  set_number_field(message, 1, @reflect.Int64(seconds))
  if nanos != 0 {
    set_number_field(message, 2, @reflect.Int32(nanos))
  }
}

///|
fn duration_from_json(
  message : &@reflect.Message,
  value : @cjson.Json,
) -> Unit raise Refused {
  let text = match value {
    @cjson.Json::String(text) => text
    _ => raise Syntax("expected a duration string")
  }
  let (seconds, nanos) = parse_duration(text)
  set_number_field(message, 1, @reflect.Int64(seconds))
  if nanos != 0 {
    set_number_field(message, 2, @reflect.Int32(nanos))
  }
}
