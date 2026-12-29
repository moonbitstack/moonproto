///|
/// Register the well-known types too, so a request that names one resolves.
pub fn register_known_types() -> Unit {
  @known.register_all()
}

///|
/// Register the message types the official runner names: proto2, proto3,
/// editions and edition-unstable test schemas. Their descriptors come from the
/// pinned descriptor set, so the testee has no build-time dependency on protoc.
pub fn register_official_types() -> Unit {
  for file in official_files() {
    let built = @desc.build_file(file) catch { _ => continue }
    @reflect.global_files.register(built) catch {
      _ => ()
    }
    register_official_file(built)
  }
}

///|
fn register_official_file(file : @reflect.FileDescriptor) -> Unit {
  register_official_messages(file.messages)
  for item in file.enums {
    @reflect.global_types.register_enum(@dynamic.new_enum_type(item)) catch {
      _ => ()
    }
  }
  for extension in file.extensions {
    @reflect.global_types.register_extension(
      @dynamic.new_extension_type(extension),
    ) catch {
      _ => ()
    }
  }
}

///|
fn register_official_messages(
  messages : Array[@reflect.MessageDescriptor],
) -> Unit {
  for message in messages {
    @reflect.global_types.register_message(@dynamic.new_message_type(message)) catch {
      _ => ()
    }
    for item in message.nested_enums {
      @reflect.global_types.register_enum(@dynamic.new_enum_type(item)) catch {
        _ => ()
      }
    }
    for item in message.nested_extensions {
      @reflect.global_types.register_extension(
        @dynamic.new_extension_type(item),
      ) catch {
        _ => ()
      }
    }
    register_official_messages(message.nested_messages)
  }
}

///|
pub fn register_test_types() -> Unit {
  let built = @desc.build_file(test_descriptor()) catch { _ => return }
  @reflect.global_files.register(built) catch {
    _ => ()
  }
  register_global(built.messages)
  for item in built.enums {
    @reflect.global_types.register_enum(@dynamic.new_enum_type(item)) catch {
      _ => ()
    }
  }
}

///|
fn register_global(messages : Array[@reflect.MessageDescriptor]) -> Unit {
  for message in messages {
    @reflect.global_types.register_message(@dynamic.new_message_type(message)) catch {
      _ => ()
    }
    register_global(message.nested_messages)
  }
}

///|
fn find_type(name : String) -> &@reflect.MessageType? {
  @reflect.global_types.find_message_by_name(name)
}

///|
fn get_string(message : &@reflect.Message, number : Int32) -> String {
  match message.descriptor().field_by_number(number) {
    Some(field) =>
      if message.has(field) {
        message.get(field).string()
      } else {
        ""
      }
    None => ""
  }
}

///|
fn get_int(message : &@reflect.Message, number : Int32) -> Int32 {
  match message.descriptor().field_by_number(number) {
    Some(field) =>
      if message.has(field) {
        match message.get(field) {
          @reflect.Enum(value) => value
          value => value.int().to_int()
        }
      } else {
        0
      }
    None => 0
  }
}

///|
fn get_bytes(message : &@reflect.Message, number : Int32) -> Bytes {
  match message.descriptor().field_by_number(number) {
    Some(field) =>
      if message.has(field) {
        message.get(field).bytes()
      } else {
        b""
      }
    None => b""
  }
}

///|
fn has_field(message : &@reflect.Message, number : Int32) -> Bool {
  match message.descriptor().field_by_number(number) {
    Some(field) => message.has(field)
    None => false
  }
}

///|
fn set_string(
  message : &@reflect.Message,
  number : Int32,
  text : String,
) -> Unit {
  match message.descriptor().field_by_number(number) {
    Some(field) => message.set(field, @reflect.String(text))
    None => ()
  }
}

///|
fn set_bytes(
  message : &@reflect.Message,
  number : Int32,
  value : Bytes,
) -> Unit {
  match message.descriptor().field_by_number(number) {
    Some(field) => message.set(field, @reflect.Bytes(value))
    None => ()
  }
}

///|
/// Answer one request: read the payload in the format it carries, write it in
/// the requested one.
pub fn handle(request_bytes : Bytes) -> Bytes {
  let request_type = match
    conformance_types.find_message_by_name("conformance.ConformanceRequest") {
    Some(found) => found
    None => return b""
  }
  let request = request_type.new_message()
  @proto.decode(request_bytes, request) catch {
    _ => return error_response("could not decode the request", 2)
  }
  let message_type = get_string(request, 4)
  let output_format = get_int(request, 3)
  let test_category = get_int(request, 5)
  let message_type_info = match find_type(message_type) {
    Some(found) => found
    None => return error_response("unknown message type " + message_type, 2)
  }
  let message = message_type_info.new_message()
  let decoded = if has_field(request, 1) {
    @proto.decode(get_bytes(request, 1), message) catch {
      err => {
        let _ = err
        return error_response("binary parse failed", 1)
      }
    }
    true
  } else if has_field(request, 2) {
    // Category 3 asks for unknown JSON fields to be discarded rather than
    // refused, which is an optional part of the conformance protocol.
    let options = if test_category == 3 {
      { ..@json.unmarshal_options, discard_unknown: true, }
    } else {
      @json.unmarshal_options
    }
    @json.decode(get_string(request, 2), message, unmarshal_options=options) catch {
      _ => return error_response("json parse failed", 1)
    }
    true
  } else if has_field(request, 8) {
    @text.decode(get_string(request, 8), message) catch {
      _ => return error_response("text parse failed", 1)
    }
    true
  } else {
    false
  }
  if !decoded {
    return error_response("no payload", 1)
  }
  let response = match
    conformance_types.find_message_by_name("conformance.ConformanceResponse") {
    Some(found) => found.new_message()
    None => return b""
  }
  let encoded = if output_format == 1 {
    let bytes = @proto.encode(message) catch {
      _ => return error_response("binary serialize failed", 6)
    }
    set_bytes(response, 3, bytes)
    true
  } else if output_format == 2 {
    let text = @json.encode(message) catch {
      _ => return error_response("json serialize failed", 6)
    }
    set_string(response, 4, text)
    true
  } else if output_format == 4 {
    let text = @text.encode(message) catch {
      _ => return error_response("text serialize failed", 6)
    }
    // Field 7 is `jspb_payload` in conformance.proto; the harness that
    // predates the official runner reads the text answer from there. Writing
    // both keeps that harness and the official runner, which reads field 8,
    // in agreement. Field 8 is last, so the runner's oneof ends on it.
    set_string(response, 7, text)
    set_string(response, 8, text)
    true
  } else {
    false
  }
  if !encoded {
    return error_response(
      "unsupported output format " + output_format.to_string(),
      2,
    )
  }
  @proto.encode(response) catch {
    _ => b""
  }
}

///|
fn error_response(text : String, field : Int32) -> Bytes {
  let response = match
    conformance_types.find_message_by_name("conformance.ConformanceResponse") {
    Some(found) => found.new_message()
    None => return b""
  }
  // 1 parse_error, 2 runtime_error, 6 serialize_error.
  set_string(response, field, text)
  @proto.encode(response) catch {
    _ => b""
  }
}
