///|
fn field_mask_from_json(
  message : &@reflect.Message,
  value : @cjson.Json,
) -> Unit raise Refused {
  let text = match value {
    @cjson.Json::String(text) => text
    _ => raise Syntax("expected a field mask string")
  }
  match message.descriptor().field_by_number(1) {
    Some(field) => {
      // Every path is read before any is stored, so a malformed path leaves the
      // message as it was.
      let paths : Array[String] = []
      if text.length() > 0 {
        for part in text.split(",") {
          paths.push(field_mask_path(part))
        }
      }
      let list = message.mutable(field).list()
      for path in paths {
        list.append(@reflect.String(path))
      }
    }
    None => ()
  }
}

///|
/// A FieldMask path is lowerCamelCase in JSON and snake_case in the message.
/// The dots between segments are part of the path in both forms; underscores
/// and other characters are not valid in the JSON form.
fn field_mask_path(text : StringView) -> String raise Refused {
  let mut result = ""
  let mut i = 0
  while i < text.length() {
    let code = text[i].to_int()
    if code >= 65 && code <= 90 {
      result = result + "_" + (code + 32).unsafe_to_char().to_string()
    } else if (code >= 97 && code <= 122) ||
      (code >= 48 && code <= 57) ||
      code == 46 {
      result = result + code.unsafe_to_char().to_string()
    } else {
      raise BadValue("field mask")
    }
    i = i + 1
  }
  result
}

///|
/// The other direction of `field_mask_path`: an underscore starts a capital in
/// the JSON form, and the dots stay where they were.
fn field_mask_json_path(path : String) -> String {
  let mut result = ""
  let mut capital = false
  for ch in path {
    let code = ch.to_int()
    if code == 95 {
      capital = true
    } else if code == 46 {
      result = result + "."
      capital = false
    } else if capital && code >= 97 && code <= 122 {
      result = result + (code - 32).unsafe_to_char().to_string()
      capital = false
    } else {
      result = result + ch.to_string()
      capital = false
    }
  }
  result
}

///|
fn any_from_json(
  message : &@reflect.Message,
  value : @cjson.Json,
  opts : UnmarshalOptions,
  depth : Int32,
) -> Unit raise Refused {
  let object = match value {
    @cjson.Json::Object(fields) => fields
    _ => raise Syntax("expected an object for Any")
  }
  let type_url = match object.get("@type") {
    Some(@cjson.Json::String(text)) => text
    // Without @type the object is an Any in its own schema, not a packed
    // message. An empty object is a completely unset Any.
    None => {
      object_from_json(message, value, opts, depth)
      return
    }
    _ => raise BadValue("@type")
  }
  let name = type_url_after_slash(type_url)
  let message_type = match @reflect.global_types.find_message_by_name(name) {
    Some(found) => found
    None => raise NoType(name)
  }
  let nested = message_type.new_message()
  let rest : Map[String, @cjson.Json] = Map([])
  for pair in object {
    if pair.0 != "@type" {
      rest.set(pair.0, pair.1)
    }
  }
  // Well-known types use `{"@type": ..., "value": <their JSON form>}` rather
  // than a second object of their own fields.
  let body = if any_custom_json(name) {
    match rest.get("value") {
      Some(item) => item
      None => @cjson.Json::object(rest)
    }
  } else {
    @cjson.Json::object(rest)
  }
  message_from_json(nested, body, opts, depth + 1)
  let body = @proto.encode(nested) catch { _ => raise BadValue("Any.value") }
  set_number_field(message, 1, @reflect.String(type_url))
  set_number_field(message, 2, @reflect.Bytes(body))
}

///|
/// The types whose Any JSON representation carries a `value` member holding
/// their custom JSON form instead of their own fields.
fn any_custom_json(name : String) -> Bool {
  name == "google.protobuf.Any" ||
  name == "google.protobuf.Timestamp" ||
  name == "google.protobuf.Duration" ||
  name == "google.protobuf.FieldMask" ||
  name == "google.protobuf.Struct" ||
  name == "google.protobuf.Value" ||
  name == "google.protobuf.ListValue" ||
  name == "google.protobuf.Empty" ||
  (name.has_prefix("google.protobuf.") && name.has_suffix("Value"))
}

// -- time formatting --------------------------------------------------------

///|
/// Days since 1970-01-01 to a civil date, after Howard Hinnant's algorithm.
fn civil_from_days(days : Int64) -> (Int64, Int32, Int32) {
  let z = days + 719468L
  let era = if z >= 0L { z / 146097L } else { (z - 146096L) / 146097L }
  let doe = z - era * 146097L
  let yoe = (doe - doe / 1460L + doe / 36524L - doe / 146096L) / 365L
  let y = yoe + era * 400L
  let doy = doe - (365L * yoe + yoe / 4L - yoe / 100L)
  let mp = (5L * doy + 2L) / 153L
  let d = doy - (153L * mp + 2L) / 5L + 1L
  let m = if mp < 10L { mp + 3L } else { mp - 9L }
  let year = if m <= 2L { y + 1L } else { y }
  (year, m.to_int(), d.to_int())
}

///|
fn pad2(value : Int32) -> String {
  if value < 10 {
    "0" + value.to_string()
  } else {
    value.to_string()
  }
}

///|
/// The year is always four digits, including year 1 at the lower bound.
fn pad4(value : Int64) -> String {
  let text = value.to_string()
  let mut result = ""
  for _ in 0..<(4 - text.length()) {
    result = result + "0"
  }
  result + text
}

///|
fn pad9(value : Int32) -> String {
  let text = value.to_string()
  let mut result = ""
  for _ in 0..<(9 - text.length()) {
    result = result + "0"
  }
  result + text
}

///|
fn format_timestamp(seconds : Int64, nanos : Int32) -> String {
  let days = if seconds >= 0L {
    seconds / 86400L
  } else {
    (seconds - 86399L) / 86400L
  }
  let rem = seconds - days * 86400L
  let (year, month, day) = civil_from_days(days)
  let hour = (rem / 3600L).to_int()
  let minute = (rem % 3600L / 60L).to_int()
  let second = (rem % 60L).to_int()
  let base = pad4(year) +
    "-" +
    pad2(month) +
    "-" +
    pad2(day) +
    "T" +
    pad2(hour) +
    ":" +
    pad2(minute) +
    ":" +
    pad2(second)
  if nanos == 0 {
    base + "Z"
  } else {
    base + "." + pad9(nanos) + "Z"
  }
}
