///|
fn struct_to_json(
  message : &@reflect.Message,
  opts : MarshalOptions,
  depth : Int32,
) -> @cjson.Json raise Refused {
  let out : Map[String, @cjson.Json] = Map([])
  match message_field_by_name(message, "fields") {
    Some(field) =>
      if message.has(field) {
        let entries : Array[(@reflect.MapKey, @reflect.Value)] = []
        message
        .get(field)
        .map()
        .range(fn(key, value) {
          entries.push((key, value))
          true
        })
        for entry in entries {
          out.set(
            map_key_to_string(entry.0),
            value_to_json(entry.1.message(), opts, depth),
          )
        }
      }
    None => ()
  }
  @cjson.Json::object(out)
}

///|
fn list_value_to_json(
  message : &@reflect.Message,
  opts : MarshalOptions,
  depth : Int32,
) -> @cjson.Json raise Refused {
  let items : Array[@cjson.Json] = []
  match message_field_by_name(message, "values") {
    Some(field) =>
      if message.has(field) {
        let list = message.get(field).list()
        for i in 0..<list.length() {
          items.push(value_to_json(list.get(i).message(), opts, depth))
        }
      }
    None => ()
  }
  @cjson.Json::array(items)
}

///|
fn value_to_json(
  message : &@reflect.Message,
  opts : MarshalOptions,
  depth : Int32,
) -> @cjson.Json raise Refused {
  for field in message.descriptor().fields {
    if message.has(field) {
      let value = message.get(field)
      return match field.name {
        "null_value" => @cjson.Json::null()
        "number_value" => float_json(value.float())
        "string_value" => @cjson.Json::string(value.string())
        "bool_value" => @cjson.Json::boolean(value.bool())
        "struct_value" => struct_to_json(value.message(), opts, depth)
        "list_value" => list_value_to_json(value.message(), opts, depth)
        _ => @cjson.Json::null()
      }
    }
  }
  // An unset Value is JSON null, not an error.
  @cjson.Json::null()
}

///|
fn struct_from_json(
  message : &@reflect.Message,
  value : @cjson.Json,
  opts : UnmarshalOptions,
  depth : Int32,
) -> Unit raise Refused {
  let object = match value {
    @cjson.Json::Object(fields) => fields
    @cjson.Json::Null => return
    _ => raise Syntax("expected an object for Struct")
  }
  let field = match message_field_by_name(message, "fields") {
    Some(field) => field
    None => return
  }
  let map = message.mutable(field).map()
  for pair in object {
    let nested = map.mutable(@reflect.String(pair.0))
    value_from_json(nested.message(), pair.1, opts, depth + 1)
  }
}

///|
fn list_value_from_json(
  message : &@reflect.Message,
  value : @cjson.Json,
  opts : UnmarshalOptions,
  depth : Int32,
) -> Unit raise Refused {
  let items = match value {
    @cjson.Json::Array(items) => items
    @cjson.Json::Null => return
    _ => raise Syntax("expected an array for ListValue")
  }
  let field = match message_field_by_name(message, "values") {
    Some(field) => field
    None => return
  }
  let list = message.mutable(field).list()
  for item in items {
    let element = list.append_mutable()
    value_from_json(element.message(), item, opts, depth + 1)
  }
}

///|
fn value_from_json(
  message : &@reflect.Message,
  value : @cjson.Json,
  opts : UnmarshalOptions,
  depth : Int32,
) -> Unit raise Refused {
  if depth > opts.recursion_limit {
    raise Recursion(opts.recursion_limit)
  }
  // A Value may be filled more than once (a map entry or a re-parsed Any).
  // Clear the oneof so the previous choice cannot survive alongside the new.
  for field in message.descriptor().fields {
    message.clear(field)
  }
  match value {
    @cjson.Json::Null =>
      match message_field_by_name(message, "null_value") {
        Some(field) => message.set(field, @reflect.Enum(0))
        None => ()
      }
    @cjson.Json::True =>
      match message_field_by_name(message, "bool_value") {
        Some(field) => message.set(field, @reflect.Bool(true))
        None => ()
      }
    @cjson.Json::False =>
      match message_field_by_name(message, "bool_value") {
        Some(field) => message.set(field, @reflect.Bool(false))
        None => ()
      }
    @cjson.Json::Number(number, ..) =>
      match message_field_by_name(message, "number_value") {
        Some(field) => message.set(field, @reflect.Double(number))
        None => ()
      }
    @cjson.Json::String(text) =>
      match message_field_by_name(message, "string_value") {
        Some(field) => message.set(field, @reflect.String(text))
        None => ()
      }
    @cjson.Json::Array(_) =>
      match message_field_by_name(message, "list_value") {
        Some(field) =>
          list_value_from_json(
            message.mutable(field).message(),
            value,
            opts,
            depth + 1,
          )
        None => ()
      }
    @cjson.Json::Object(_) =>
      match message_field_by_name(message, "struct_value") {
        Some(field) =>
          struct_from_json(
            message.mutable(field).message(),
            value,
            opts,
            depth + 1,
          )
        None => ()
      }
  }
}

///|
fn field_from_json(
  message : &@reflect.Message,
  field : @reflect.FieldDescriptor,
  value : @cjson.Json,
  opts : UnmarshalOptions,
  depth : Int32,
) -> Unit raise Refused {
  if value is @cjson.Json::Null {
    // `google.protobuf.Value` maps JSON null to NullValue, not to an unset
    // field. Every other message field is cleared by null.
    match field.message_type {
      Some("google.protobuf.Value") =>
        value_from_json(message.mutable(field).message(), value, opts, depth)
      _ => message.clear(field)
    }
    return
  }
  if field.is_map {
    let object = match value {
      @cjson.Json::Object(fields) => fields
      _ => raise Syntax("expected an object for " + field.name)
    }
    let map = message.mutable(field).map()
    let value_field = match field.map_value_field {
      Some(item) => item
      None => return
    }
    for pair in object {
      let key = match string_to_map_key(pair.0, field) {
        Some(key) => key
        None => raise BadValue(field.name)
      }
      if value_field.kind.is_message() {
        if pair.1 is @cjson.Json::Null {
          raise Syntax("expected a message for " + value_field.name)
        }
        let nested = map.new_value()
        if !nested.is_valid() {
          match value_field.message_type {
            Some(name) => raise NoType(name)
            None => raise BadValue(value_field.name)
          }
        }
        message_from_json(nested.message(), pair.1, opts, depth + 1)
        map.set(key, nested)
      } else {
        map.set(key, json_to_value(value_field, pair.1, opts, depth))
      }
    }
    return
  }
  if field.is_list() {
    let items = match value {
      @cjson.Json::Array(items) => items
      _ => raise Syntax("expected an array for " + field.name)
    }
    let list = message.mutable(field).list()
    for item in items {
      if field.kind.is_message() {
        if item is @cjson.Json::Null {
          raise Syntax("expected a message for " + field.name)
        }
        let nested = list.new_element()
        if !nested.is_valid() {
          match field.message_type {
            Some(name) => raise NoType(name)
            None => raise BadValue(field.name)
          }
        }
        message_from_json(nested.message(), item, opts, depth + 1)
        list.append(nested)
      } else {
        list.append(json_to_value(field, item, opts, depth))
      }
    }
    return
  }
  if field.kind.is_message() {
    let target = message.mutable(field).message()
    message_from_json(target, value, opts, depth + 1)
    return
  }
  message.set(field, json_to_value(field, value, opts, depth))
}

///|
fn json_to_value(
  field : @reflect.FieldDescriptor,
  value : @cjson.Json,
  opts : UnmarshalOptions,
  depth : Int32,
) -> @reflect.Value raise Refused {
  let _ = opts
  let _ = depth
  match field.kind {
    @reflect.Bool =>
      match value {
        @cjson.Json::True => @reflect.Bool(true)
        @cjson.Json::False => @reflect.Bool(false)
        _ => raise BadValue(field.name)
      }
    @reflect.String =>
      match value {
        @cjson.Json::String(text) => @reflect.String(text)
        _ => raise BadValue(field.name)
      }
    @reflect.Bytes =>
      match value {
        @cjson.Json::String(text) =>
          // The mapping takes either alphabet, with or without the padding.
          @reflect.Bytes(
            @base64.decode_any(text) catch {
              _ => raise BadBase64(field.name)
            },
          )
        _ => raise BadValue(field.name)
      }
    @reflect.Int32 | @reflect.Sint32 | @reflect.Sfixed32 =>
      @reflect.Int32(int32_from_json(value, field.name))
    @reflect.Uint32 | @reflect.Fixed32 =>
      @reflect.Uint32(uint32_from_json(value, field.name))
    @reflect.Int64 | @reflect.Sint64 | @reflect.Sfixed64 =>
      @reflect.Int64(parse_int64(numeric_text(value, field.name)))
    @reflect.Uint64 | @reflect.Fixed64 =>
      @reflect.Uint64(parse_uint64(numeric_text(value, field.name)))
    @reflect.Float => {
      let number = float_value(value, field.name)
      let narrow = @float.Float::from_double(number)
      if narrow.is_inf() && !number.is_inf() {
        raise BadValue(field.name)
      }
      @reflect.Float(narrow)
    }
    @reflect.Double => @reflect.Double(float_value(value, field.name))
    @reflect.Enum => enum_from_json(field, value)
    @reflect.Message | @reflect.Group => {
      if value is @cjson.Json::Null {
        raise Syntax("expected a message for " + field.name)
      }
      // This is an element of a list or a map value, not the container field.
      // `new_field_value` would build a list for a repeated field and the
      // following `.message()` would abort.
      let nested = @reflect.new_element_value(field.kind, field.message_type)
      if !nested.is_valid() {
        match field.message_type {
          Some(name) => raise NoType(name)
          None => raise BadValue(field.name)
        }
      }
      message_from_json(nested.message(), value, opts, depth + 1)
      nested
    }
  }
}

///|
/// Exact decimal digits of a JSON number. A JSON parser is allowed to read a
/// number into an IEEE-754 double, so `repr` is the only lossless source for a
