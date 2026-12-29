///|
fn message_to_json(
  message : &@reflect.Message,
  opts : MarshalOptions,
  depth : Int32,
) -> @cjson.Json raise Refused {
  if depth > 100 {
    raise Recursion(100)
  }
  let full = message.descriptor().full_name
  match full {
    "google.protobuf.Any" => any_to_json(message, opts, depth)
    "google.protobuf.Timestamp" => timestamp_to_json(message)
    "google.protobuf.Duration" => duration_to_json(message)
    "google.protobuf.BoolValue"
    | "google.protobuf.Int32Value"
    | "google.protobuf.Int64Value"
    | "google.protobuf.UInt32Value"
    | "google.protobuf.UInt64Value"
    | "google.protobuf.FloatValue"
    | "google.protobuf.DoubleValue"
    | "google.protobuf.StringValue"
    | "google.protobuf.BytesValue" => wrapper_to_json(message, opts)
    "google.protobuf.FieldMask" => field_mask_to_json(message)
    "google.protobuf.Empty" => @cjson.Json::empty_object()
    "google.protobuf.Struct" => struct_to_json(message, opts, depth)
    "google.protobuf.Value" => value_to_json(message, opts, depth)
    "google.protobuf.ListValue" => list_value_to_json(message, opts, depth)
    _ => object_to_json(message, opts, depth)
  }
}

///|
fn object_to_json(
  message : &@reflect.Message,
  opts : MarshalOptions,
  depth : Int32,
) -> @cjson.Json raise Refused {
  let desc = message.descriptor()
  let fields : Map[String, @cjson.Json] = Map([])
  for field in desc.fields {
    if !active_oneof_member(message, desc, field) {
      continue
    }
    let name = if opts.use_proto_names { field.name } else { field.json_name }
    if field.is_map {
      let mut emit = opts.emit_unpopulated || opts.emit_default_values
      if !emit && message.has(field) {
        emit = message.get(field).map().length() > 0
      }
      if emit {
        fields.set(name, map_to_json(field, message, opts, depth))
      }
    } else if field.is_list() {
      let mut emit = opts.emit_unpopulated || opts.emit_default_values
      if !emit && message.has(field) {
        emit = message.get(field).list().length() > 0
      }
      if emit {
        fields.set(name, list_to_json(field, message, opts, depth))
      }
    } else if @reflect.is_populated(message, field) {
      // A proto3 scalar without presence is absent when it holds its zero,
      // even if the input explicitly mentioned it; `is_populated` is what says
      // so, and the binary encoder asks the same question.
      fields.set(name, singular_to_json(field, message.get(field), opts, depth))
    } else if opts.emit_unpopulated || opts.emit_default_values {
      fields.set(name, default_to_json(field, opts, depth))
    }
  }
  // An extension is keyed by its full name in brackets, which is how the JSON
  // form keeps it from colliding with a declared field.
  let extensions : Array[@reflect.FieldDescriptor] = []
  message.range_extensions(fn(field, _value) {
    extensions.push(field)
    true
  })
  for field in extensions {
    let name = "[" + field.full_name + "]"
    if field.is_list() {
      fields.set(name, list_to_json(field, message, opts, depth))
    } else {
      fields.set(name, singular_to_json(field, message.get(field), opts, depth))
    }
  }
  @cjson.Json::object(fields)
}

///|
/// A wire payload may carry two members of the same oneof; only the active one
/// belongs in JSON, otherwise the resulting object cannot be parsed back.
fn active_oneof_member(
  message : &@reflect.Message,
  desc : @reflect.MessageDescriptor,
  field : @reflect.FieldDescriptor,
) -> Bool {
  match field.oneof_index {
    Some(index) => {
      if index < 0 || index >= desc.oneofs.length() {
        return true
      }
      let oneof = desc.oneofs[index]
      if oneof.synthetic {
        return true
      }
      match message.which_oneof(oneof) {
        Some(number) => number == field.number
        None => true
      }
    }
    None => true
  }
}

///|
fn map_to_json(
  field : @reflect.FieldDescriptor,
  message : &@reflect.Message,
  opts : MarshalOptions,
  depth : Int32,
) -> @cjson.Json raise Refused {
  let out : Map[String, @cjson.Json] = Map([])
  let entries : Array[(@reflect.MapKey, @reflect.Value)] = []
  if message.has(field) {
    message
    .get(field)
    .map()
    .range(fn(key, value) {
      entries.push((key, value))
      true
    })
  }
  match field.map_value_field {
    Some(value_field) =>
      for entry in entries {
        out.set(
          map_key_to_string(entry.0),
          singular_to_json(value_field, entry.1, opts, depth),
        )
      }
    None => ()
  }
  @cjson.Json::object(out)
}

///|
fn list_to_json(
  field : @reflect.FieldDescriptor,
  message : &@reflect.Message,
  opts : MarshalOptions,
  depth : Int32,
) -> @cjson.Json raise Refused {
  let items : Array[@cjson.Json] = []
  if message.has(field) {
    let list = message.get(field).list()
    for i in 0..<list.length() {
      items.push(singular_to_json(field, list.get(i), opts, depth))
    }
  }
  @cjson.Json::array(items)
}

///|
fn default_to_json(
  field : @reflect.FieldDescriptor,
  opts : MarshalOptions,
  depth : Int32,
) -> @cjson.Json raise Refused {
  let value = @reflect.default_for(field)
  if field.kind.is_message() {
    @cjson.Json::null()
  } else {
    singular_to_json(field, value, opts, depth)
  }
}

///|
fn singular_to_json(
  field : @reflect.FieldDescriptor,
  value : @reflect.Value,
  opts : MarshalOptions,
  depth : Int32,
) -> @cjson.Json raise Refused {
  match field.kind {
    @reflect.Bool => @cjson.Json::boolean(value.bool())
    @reflect.String => @cjson.Json::string(value.string())
    @reflect.Bytes => @cjson.Json::string(@base64.encode(value.bytes()[:]))
    @reflect.Int32 | @reflect.Sint32 | @reflect.Sfixed32 =>
      number_json(value.int())
    @reflect.Uint32 | @reflect.Fixed32 =>
      number_json(value.uint().reinterpret_as_int64())
    @reflect.Int64 | @reflect.Sint64 | @reflect.Sfixed64 =>
      @cjson.Json::string(value.int().to_string())
    @reflect.Uint64 | @reflect.Fixed64 =>
      @cjson.Json::string(value.uint().to_string())
    @reflect.Float | @reflect.Double => float_json(value.float())
    @reflect.Enum => enum_to_json(field, value.enum_number(), opts)
    @reflect.Message | @reflect.Group =>
      message_to_json(value.message(), opts, depth + 1)
  }
}

///|
fn number_json(value : Int64) -> @cjson.Json {
  @cjson.Json::number(value.to_double(), repr=value.to_string())
}

///|
fn float_json(value : Double) -> @cjson.Json {
  if value.is_nan() {
    @cjson.Json::string("NaN")
  } else if value.is_inf() {
    if value > 0.0 {
      @cjson.Json::string("Infinity")
    } else {
      @cjson.Json::string("-Infinity")
    }
  } else {
    // Core's `to_string` drops the sign of a negative zero, but the sign is
    // part of the value: it is written as `-0` and reads back as one.
    let repr = if value == 0.0 && !@reflect.is_plain_zero(value) {
      "-0"
    } else {
      value.to_string()
    }
    @cjson.Json::number(value, repr~)
  }
}

///|
fn find_enum_desc(name : String) -> @reflect.EnumDescriptor? {
  match @reflect.global_files.find_enum_by_name(name) {
    Some(desc) => Some(desc)
    None =>
      match @reflect.global_types.find_enum_by_name(name) {
        Some(enum_type) => Some(enum_type.descriptor())
        None => None
      }
  }
}

///|
fn enum_to_json(
  field : @reflect.FieldDescriptor,
  number : Int32,
  opts : MarshalOptions,
) -> @cjson.Json {
  if opts.use_enum_numbers {
    return number_json(number.to_int64())
  }
  match field.enum_type {
    Some(name) =>
      match find_enum_desc(name) {
        Some(desc) =>
          match desc.value_by_number(number) {
            Some(value) => @cjson.Json::string(value.name)
            None => number_json(number.to_int64())
          }
        None => number_json(number.to_int64())
      }
    None => number_json(number.to_int64())
  }
}

///|
fn map_key_to_string(key : @reflect.MapKey) -> String {
  match key {
    @reflect.Bool(value) => if value { "true" } else { "false" }
    @reflect.Int32(value) => value.to_string()
    @reflect.Int64(value) => value.to_string()
    @reflect.Uint32(value) => value.to_string()
    @reflect.Uint64(value) => value.to_string()
    @reflect.String(value) => value
  }
}

// -- well-known forms -------------------------------------------------------
