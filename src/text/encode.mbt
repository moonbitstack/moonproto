///|
fn encode_message(
  buf : Buffer,
  message : &@reflect.Message,
  opts : MarshalOptions,
  depth : Int32,
) -> Unit raise Refused {
  if depth > 100 {
    raise Recursion(100)
  }
  // An Any prints as the type's own text inside a bracketed type URL, so the
  // reader sees the payload rather than an opaque byte string.
  if message.descriptor().full_name == "google.protobuf.Any" &&
    encode_any_text(buf, message, opts, depth) {
    return
  }
  for field in message.descriptor().fields {
    if field.is_map {
      if message.has(field) {
        let entries : Array[(@reflect.MapKey, @reflect.Value)] = []
        message
        .get(field)
        .map()
        .range(fn(key, value) {
          entries.push((key, value))
          true
        })
        match (field.map_key_field, field.map_value_field) {
          (Some(key_field), Some(value_field)) =>
            for entry in entries {
              write_indent(buf, opts, depth)
              buf.write_string_utf8(field.text_name)
              buf.write_string_utf8(" {")
              buf.write_string_utf8("\n")
              write_indent(buf, opts, depth + 1)
              buf.write_string_utf8(key_field.text_name + ": ")
              scalar_text(buf, key_field, entry.0.value(), opts)
              buf.write_string_utf8("\n")
              write_indent(buf, opts, depth + 1)
              buf.write_string_utf8(value_field.text_name + ": ")
              value_text(buf, value_field, entry.1, opts, depth + 1)
              buf.write_string_utf8("\n")
              write_indent(buf, opts, depth)
              buf.write_string_utf8("}\n")
            }
          _ => ()
        }
      }
    } else if field.is_list() {
      if message.has(field) {
        let list = message.get(field).list()
        for i in 0..<list.length() {
          write_indent(buf, opts, depth)
          buf.write_string_utf8(field.text_name + ": ")
          value_text(buf, field, list.get(i), opts, depth)
          buf.write_string_utf8("\n")
        }
      }
    } else if @reflect.is_populated(message, field) {
      write_indent(buf, opts, depth)
      match field.kind {
        @reflect.Message | @reflect.Group => {
          buf.write_string_utf8(field.text_name + " {\n")
          encode_message(buf, message.get(field).message(), opts, depth + 1)
          write_indent(buf, opts, depth)
          buf.write_string_utf8("}\n")
        }
        _ => {
          buf.write_string_utf8(field.text_name + ": ")
          scalar_text(buf, field, message.get(field), opts)
          buf.write_string_utf8("\n")
        }
      }
    }
  }
  // An extension is named by its full name in brackets.
  let extensions : Array[@reflect.FieldDescriptor] = []
  message.range_extensions(fn(field, _value) {
    extensions.push(field)
    true
  })
  for field in extensions {
    write_extension_text(buf, message, field, opts, depth)
  }
}

///|
fn write_extension_text(
  buf : Buffer,
  message : &@reflect.Message,
  field : @reflect.FieldDescriptor,
  opts : MarshalOptions,
  depth : Int32,
) -> Unit raise Refused {
  let label = "[" + field.full_name + "]"
  if field.is_list() {
    let list = message.get(field).list()
    for i in 0..<list.length() {
      write_indent(buf, opts, depth)
      buf.write_string_utf8(label + ": ")
      value_text(buf, field, list.get(i), opts, depth)
      buf.write_string_utf8("\n")
    }
  } else {
    write_indent(buf, opts, depth)
    match field.kind {
      @reflect.Message | @reflect.Group => {
        buf.write_string_utf8(label + " {\n")
        encode_message(buf, message.get(field).message(), opts, depth + 1)
        write_indent(buf, opts, depth)
        buf.write_string_utf8("}\n")
      }
      _ => {
        buf.write_string_utf8(label + ": ")
        scalar_text(buf, field, message.get(field), opts)
        buf.write_string_utf8("\n")
      }
    }
  }
}

///|
/// The last path segment of a type URL, which is the type's full name.
fn type_url_name(url : String) -> String {
  let mut start = 0
  let mut i = 0
  while i < url.length() {
    if char_at(url, i) == '/' {
      start = i + 1
    }
    i = i + 1
  }
  url[start:url.length()].to_owned()
}

///|
/// Write the expanded form of an `Any`, returning false when there is nothing
/// to expand (no type URL, or a type that is not registered).
fn encode_any_text(
  buf : Buffer,
  message : &@reflect.Message,
  opts : MarshalOptions,
  depth : Int32,
) -> Bool raise Refused {
  let desc = message.descriptor()
  let type_field = match desc.field_by_number(1) {
    Some(field) => field
    None => return false
  }
  let value_field = match desc.field_by_number(2) {
    Some(field) => field
    None => return false
  }
  if !message.has(type_field) {
    return false
  }
  let url = message.get(type_field).string()
  let name = type_url_name(url)
  let message_type = match @reflect.global_types.find_message_by_name(name) {
    Some(found) => found
    None => return false
  }
  let nested = message_type.new_message()
  if message.has(value_field) {
    @proto.decode(message.get(value_field).bytes(), nested) catch {
      _ => return false
    }
  }
  write_indent(buf, opts, depth)
  buf.write_string_utf8("[" + url + "] {\n")
  encode_message(buf, nested, opts, depth + 1)
  write_indent(buf, opts, depth)
  buf.write_string_utf8("}\n")
  true
}

///|
fn write_indent(buf : Buffer, opts : MarshalOptions, depth : Int32) -> Unit {
  if opts.multiline {
    for _ in 0..<depth {
      buf.write_string_utf8(opts.indent)
    }
  }
}

///|
fn value_text(
  buf : Buffer,
  field : @reflect.FieldDescriptor,
  value : @reflect.Value,
  opts : MarshalOptions,
  depth : Int32,
) -> Unit raise Refused {
  match field.kind {
    @reflect.Message | @reflect.Group =>
      encode_message(buf, value.message(), opts, depth)
    _ => scalar_text(buf, field, value, opts)
  }
}

///|
fn scalar_text(
  buf : Buffer,
  field : @reflect.FieldDescriptor,
  value : @reflect.Value,
  opts : MarshalOptions,
) -> Unit {
  match field.kind {
    @reflect.Bool =>
      buf.write_string_utf8(if value.bool() { "true" } else { "false" })
    @reflect.Int32 | @reflect.Sint32 | @reflect.Sfixed32 =>
      buf.write_string_utf8(value.int().to_string())
    @reflect.Int64 | @reflect.Sint64 | @reflect.Sfixed64 =>
      buf.write_string_utf8(value.int().to_string())
    @reflect.Uint32 | @reflect.Fixed32 =>
      buf.write_string_utf8(value.uint().to_string())
    @reflect.Uint64 | @reflect.Fixed64 =>
      buf.write_string_utf8(value.uint().to_string())
    @reflect.Float | @reflect.Double => {
      let number = value.float()
      if number.is_nan() {
        buf.write_string_utf8("nan")
      } else if number.is_inf() {
        buf.write_string_utf8(if number > 0.0 { "inf" } else { "-inf" })
      } else if number == 0.0 &&
        number.reinterpret_as_uint64() == 0x8000_0000_0000_0000UL {
        // A negative zero is not the same value as zero, so it has to keep its
        // sign on the way out or the field stops round-tripping.
        buf.write_string_utf8("-0")
      } else {
        buf.write_string_utf8(number.to_string())
      }
    }
    @reflect.String => write_quoted(buf, value.string(), opts.emit_ascii)
    @reflect.Bytes => write_bytes_quoted(buf, value.bytes(), opts.emit_ascii)
    @reflect.Enum => {
      let number = value.enum_number()
      let mut written = false
      match field.enum_type {
        Some(name) =>
          match @reflect.global_files.find_enum_by_name(name) {
            Some(desc) =>
              match desc.value_by_number(number) {
                Some(item) => {
                  buf.write_string_utf8(item.name)
                  written = true
                }
                None => ()
              }
            None => ()
          }
        None => ()
      }
      if !written {
        buf.write_string_utf8(number.to_string())
      }
    }
    @reflect.Message | @reflect.Group => ()
  }
}

///|
fn write_quoted(buf : Buffer, text : String, ascii : Bool) -> Unit {
  buf.write_string_utf8("\"")
  for i in 0..<text.length() {
    let ch = char_at(text, i)
    write_escaped(buf, ch, ascii)
  }
  buf.write_string_utf8("\"")
}

///|
fn write_bytes_quoted(buf : Buffer, bytes : Bytes, ascii : Bool) -> Unit {
  buf.write_string_utf8("\"")
  for i in 0..<bytes.length() {
    let byte = bytes[i]
    if byte.to_int() >= 0x20 &&
      byte.to_int() < 0x7F &&
      byte.to_int() != 0x22 &&
      byte.to_int() != 0x5C {
      buf.write_byte(byte)
    } else {
      buf.write_string_utf8("\\x")
      buf.write_string_utf8(hex_digit(byte.to_int() >> 4))
      buf.write_string_utf8(hex_digit(byte.to_int() & 0xF))
    }
  }
  buf.write_string_utf8("\"")
  let _ = ascii
}

///|
fn hex_digit(value : Int32) -> String {
  match value {
    0 => "0"
    1 => "1"
    2 => "2"
    3 => "3"
    4 => "4"
    5 => "5"
    6 => "6"
    7 => "7"
    8 => "8"
    9 => "9"
    10 => "a"
    11 => "b"
    12 => "c"
    13 => "d"
    14 => "e"
    _ => "f"
  }
}

///|
fn write_escaped(buf : Buffer, ch : Char, ascii : Bool) -> Unit {
  let code = ch.to_int()
  if ch == '"' {
    buf.write_string_utf8("\\\"")
  } else if ch == '\\' {
    buf.write_string_utf8("\\\\")
  } else if ch == '\n' {
    buf.write_string_utf8("\\n")
  } else if ch == '\r' {
    buf.write_string_utf8("\\r")
  } else if ch == '\t' {
    buf.write_string_utf8("\\t")
  } else if code < 0x20 {
    buf.write_string_utf8("\\x")
    buf.write_string_utf8(hex_digit((code >> 4) & 0xF))
    buf.write_string_utf8(hex_digit(code & 0xF))
  } else if ascii && code > 0x7F {
    // Escape the UTF-8 bytes so the output is ASCII only.
    let bytes = @utf8.encode(ch.to_string())
    for i in 0..<bytes.length() {
      buf.write_string_utf8("\\x")
      buf.write_string_utf8(hex_digit(bytes[i].to_int() >> 4))
      buf.write_string_utf8(hex_digit(bytes[i].to_int() & 0xF))
    }
  } else {
    buf.write_string_utf8(ch.to_string())
  }
}

// -- parsing ----------------------------------------------------------------

///|
priv struct Parser {
  text : String
  mut pos : Int32
}
