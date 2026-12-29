///|
fn wrapper_to_json(
  message : &@reflect.Message,
  opts : MarshalOptions,
) -> @cjson.Json raise Refused {
  match message.descriptor().field_by_number(1) {
    Some(field) =>
      if message.has(field) {
        singular_to_json(field, message.get(field), opts, 1)
      } else {
        default_to_json(field, opts, 1)
      }
    None => @cjson.Json::null()
  }
}

///|
fn two_numbers(message : &@reflect.Message) -> (Int64, Int32) {
  let desc = message.descriptor()
  let seconds = match desc.field_by_number(1) {
    Some(field) =>
      if message.has(field) {
        message.get(field).int()
      } else {
        0L
      }
    None => 0L
  }
  let nanos = match desc.field_by_number(2) {
    Some(field) =>
      if message.has(field) {
        message.get(field).int().to_int()
      } else {
        0
      }
    None => 0
  }
  (seconds, nanos)
}

///|
fn timestamp_to_json(message : &@reflect.Message) -> @cjson.Json raise Refused {
  let (seconds, nanos) = two_numbers(message)
  // 0001-01-01T00:00:00Z through 9999-12-31T23:59:59Z, nanos in [0, 1e9).
  if seconds < 0L - 62135596800L ||
    seconds > 253402300799L ||
    nanos < 0 ||
    nanos > 999999999 {
    raise BadValue("timestamp")
  }
  @cjson.Json::string(format_timestamp(seconds, nanos))
}

///|
fn duration_to_json(message : &@reflect.Message) -> @cjson.Json raise Refused {
  let (seconds, nanos) = two_numbers(message)
  // Seconds and nanos must agree in sign, with |seconds| <= 315576000000.
  if seconds < 0L - 315576000000L ||
    seconds > 315576000000L ||
    nanos < 0 - 999999999 ||
    nanos > 999999999 ||
    (seconds < 0L && nanos > 0) ||
    (seconds > 0L && nanos < 0) {
    raise BadValue("duration")
  }
  @cjson.Json::string(format_duration(seconds, nanos))
}

///|
fn field_mask_to_json(message : &@reflect.Message) -> @cjson.Json {
  let desc = message.descriptor()
  match desc.field_by_number(1) {
    Some(field) =>
      if message.has(field) {
        let list = message.get(field).list()
        let parts : Array[String] = []
        for i in 0..<list.length() {
          parts.push(field_mask_json_path(list.get(i).string()))
        }
        @cjson.Json::string(join_strings(parts))
      } else {
        @cjson.Json::string("")
      }
    None => @cjson.Json::string("")
  }
}

///|
fn join_strings(parts : Array[String]) -> String {
  let mut text = ""
  let mut first = true
  for part in parts {
    if !first {
      text = text + ","
    }
    text = text + part
    first = false
  }
  text
}

///|
fn any_to_json(
  message : &@reflect.Message,
  opts : MarshalOptions,
  depth : Int32,
) -> @cjson.Json raise Refused {
  let desc = message.descriptor()
  let type_field = desc.field_by_number(1)
  let value_field = desc.field_by_number(2)
  let type_url = match type_field {
    Some(field) =>
      if message.has(field) {
        message.get(field).string()
      } else {
        ""
      }
    None => ""
  }
  if type_url.length() == 0 {
    return @cjson.Json::empty_object()
  }
  let body = match value_field {
    Some(field) =>
      if message.has(field) {
        message.get(field).bytes()
      } else {
        b""
      }
    None => b""
  }
  let name = type_url_after_slash(type_url)
  let out : Map[String, @cjson.Json] = Map([])
  out.set("@type", @cjson.Json::string(type_url))
  match @reflect.global_types.find_message_by_name(name) {
    Some(message_type) => {
      let nested = message_type.new_message()
      @proto.decode(body, nested) catch {
        _ => raise BadValue("Any.value")
      }
      let custom = message_to_json(nested, opts, depth + 1)
      // Empty has no value field; the C++ JSON parser rejects "value": {}.
      if name == "google.protobuf.Empty" {
        ()
      } else if any_custom_json(name) {
        out.set("value", custom)
      } else {
        match custom {
          @cjson.Json::Object(fields) =>
            for pair in fields {
              out.set(pair.0, pair.1)
            }
          _ => ()
        }
      }
    }
    None => raise NoType(name)
  }
  @cjson.Json::object(out)
}

///|
fn type_url_after_slash(url : String) -> String {
  let mut start = 0
  for i in 0..<url.length() {
    if url[i] == '/' {
      start = i + 1
    }
  }
  url[start:].to_owned()
}

// -- decoding ---------------------------------------------------------------

///|
fn message_from_json(
  message : &@reflect.Message,
  value : @cjson.Json,
  opts : UnmarshalOptions,
  depth : Int32,
) -> Unit raise Refused {
  if depth > opts.recursion_limit {
    raise Recursion(opts.recursion_limit)
  }
  let full = message.descriptor().full_name
  match full {
    "google.protobuf.Any" => any_from_json(message, value, opts, depth)
    "google.protobuf.Timestamp" => timestamp_from_json(message, value)
    "google.protobuf.Duration" => duration_from_json(message, value)
    "google.protobuf.BoolValue"
    | "google.protobuf.Int32Value"
    | "google.protobuf.Int64Value"
    | "google.protobuf.UInt32Value"
    | "google.protobuf.UInt64Value"
    | "google.protobuf.FloatValue"
    | "google.protobuf.DoubleValue"
    | "google.protobuf.StringValue"
    | "google.protobuf.BytesValue" => wrapper_from_json(message, value, opts)
    "google.protobuf.FieldMask" => field_mask_from_json(message, value)
    "google.protobuf.Empty" => ()
    "google.protobuf.Struct" => struct_from_json(message, value, opts, depth)
    "google.protobuf.Value" => value_from_json(message, value, opts, depth)
    "google.protobuf.ListValue" =>
      list_value_from_json(message, value, opts, depth)
    _ => object_from_json(message, value, opts, depth)
  }
}

///|
fn object_from_json(
  message : &@reflect.Message,
  value : @cjson.Json,
  opts : UnmarshalOptions,
  depth : Int32,
) -> Unit raise Refused {
  let object = match value {
    @cjson.Json::Object(fields) => fields
    _ => raise Syntax("expected an object")
  }
  // A oneof may be set once per object. `null` does not set a member, so a
  // null member followed by a real one is still valid.
  let oneofs : Array[Int32] = []
  // A field may be named once. The set is keyed on the field number, so a
  // member written as `foo_bar` and again as `fooBar` is the same refusal.
  let named : Array[Int32] = []
  for pair in object {
    let name = pair.0
    if name.has_prefix("[") && name.has_suffix("]") {
      let qualified = name[1:name.length() - 1].to_owned()
      match @reflect.global_types.find_extension_by_name(qualified) {
        Some(extension) => {
          let field = extension.descriptor()
          mark_named(named, field, name)
          field_from_json(message, field, pair.1, opts, depth)
        }
        None => if !opts.discard_unknown { raise UnknownField(name) }
      }
      continue
    }
    let field = match message.descriptor().field_by_json_name(name) {
      Some(field) => Some(field)
      None => message.descriptor().field_by_name(name)
    }
    match field {
      Some(found) => {
        mark_named(named, found, name)
        if !(pair.1 is @cjson.Json::Null) {
          match found.oneof_index {
            Some(index) => {
              for seen in oneofs {
                if seen == index {
                  raise Syntax("duplicate oneof field " + name)
                }
              }
              oneofs.push(index)
            }
            None => ()
          }
        }
        field_from_json(message, found, pair.1, opts, depth)
      }
      None => if !opts.discard_unknown { raise UnknownField(name) }
    }
  }
}

///|
/// Record that an object has already named `field`, refusing a second name for
/// it. Two members reach one field through the JSON name and the declared name,
/// which is why the bookkeeping is by number rather than by the text.
fn mark_named(
  named : Array[Int32],
  field : @reflect.FieldDescriptor,
  name : String,
) -> Unit raise Refused {
  for number in named {
    if number == field.number {
      raise Syntax("duplicate field " + name)
    }
  }
  named.push(field.number)
}

// -- Struct, Value and ListValue --------------------------------------------
//
// These three carry arbitrary JSON rather than a fixed message shape: Struct is
// an object, ListValue an array, and Value whichever JSON kind its oneof holds.

///|
fn message_field_by_name(
  message : &@reflect.Message,
  name : String,
) -> @reflect.FieldDescriptor? {
  message.descriptor().field_by_name(name)
}
