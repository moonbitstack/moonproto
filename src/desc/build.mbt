///|
/// refused rather than left dangling.
pub fn build_file(
  proto : FileDescriptorProto,
) -> @reflect.FileDescriptor raise Refused {
  let syntax = parse_syntax(proto.syntax)
  let symbols = collect_symbols(proto)
  let messages : Array[@reflect.MessageDescriptor] = []
  for message in proto.message_type {
    messages.push(
      build_message(message, proto.package_name, proto.name, syntax, symbols),
    )
  }
  let enums : Array[@reflect.EnumDescriptor] = []
  for item in proto.enum_type {
    enums.push(
      build_enum(
        item,
        proto.package_name,
        proto.name,
        syntax == @reflect.Proto2,
      ),
    )
  }
  let services : Array[@reflect.ServiceDescriptor] = []
  for service in proto.service {
    services.push(build_service(service, proto.package_name, proto.name))
  }
  let extensions : Array[@reflect.FieldDescriptor] = []
  for field in proto.extension {
    extensions.push(
      build_field(
        field,
        proto.package_name,
        proto.package_name,
        proto.name,
        syntax,
        symbols,
        None,
      ),
    )
  }
  {
    path: proto.name,
    package_name: proto.package_name,
    syntax,
    messages,
    enums,
    services,
    extensions,
    dependencies: proto.dependency,
    public_dependencies: [],
    edition: proto.edition,
    option_map: collect_options(proto),
  }
}

///|
/// Every option written in the file, keyed by the declaration it sits on: the
/// file itself under the empty key, a message by its full name, a field as
/// `Message.field`.
fn collect_options(
  proto : FileDescriptorProto,
) -> Array[(String, Array[(String, String)])] {
  let out : Array[(String, Array[(String, String)])] = []
  if proto.options.length() > 0 {
    out.push(("", proto.options))
  }
  for message in proto.message_type {
    collect_message_options(message, proto.package_name, out)
  }
  for item in proto.enum_type {
    let full = @reflect.qualify(proto.package_name, item.name)
    if item.options.length() > 0 {
      out.push((full, item.options))
    }
  }
  out
}

///|
fn collect_message_options(
  message : DescriptorProto,
  scope : String,
  out : Array[(String, Array[(String, String)])],
) -> Unit {
  let full = @reflect.qualify(scope, message.name)
  if message.options.length() > 0 {
    out.push((full, message.options))
  }
  for field in message.field {
    if field.options.length() > 0 {
      out.push((full + "." + field.name, field.options))
    }
  }
  for nested in message.nested_type {
    collect_message_options(nested, full, out)
  }
  for item in message.enum_type {
    let enum_full = full + "." + item.name
    if item.options.length() > 0 {
      out.push((enum_full, item.options))
    }
  }
}

///|
fn parse_syntax(text : String) -> @reflect.Syntax {
  match text {
    "proto2" => @reflect.Proto2
    "editions" => @reflect.Editions
    _ => @reflect.Proto3
  }
}

///|
fn build_message(
  proto : DescriptorProto,
  package_name : String,
  file_path : String,
  syntax : @reflect.Syntax,
  symbols : Array[String],
) -> @reflect.MessageDescriptor raise Refused {
  let full_name = @reflect.qualify(package_name, proto.name)
  let nested : Array[@reflect.MessageDescriptor] = []
  for item in proto.nested_type {
    nested.push(build_message(item, full_name, file_path, syntax, symbols))
  }
  let nested_extensions : Array[@reflect.FieldDescriptor] = []
  for item in proto.extension {
    nested_extensions.push(
      build_field(item, full_name, full_name, file_path, syntax, symbols, None),
    )
  }
  let enums : Array[@reflect.EnumDescriptor] = []
  for item in proto.enum_type {
    enums.push(
      build_enum(item, full_name, file_path, syntax == @reflect.Proto2),
    )
  }
  let oneofs : Array[@reflect.OneofDescriptor] = []
  for oneof in proto.oneof_decl {
    oneofs.push({ name: oneof.name, synthetic: false, field_numbers: [], })
  }
  let fields : Array[@reflect.FieldDescriptor] = []
  for field in proto.field {
    let built = build_field(
      field,
      full_name,
      full_name,
      file_path,
      syntax,
      symbols,
      Some(nested),
    )
    fields.push(built)
  }
  // Mark synthetic oneofs: a oneof whose only field carries proto3_optional.
  for i in 0..<oneofs.length() {
    let mut count = 0
    let mut synthetic = true
    for field in fields {
      match field.oneof_index {
        Some(field_oneof) =>
          if field_oneof == i {
            count = count + 1
            if !proto3_optional_of(proto, field.number) {
              synthetic = false
            }
          }
        None => ()
      }
    }
    oneofs[i] = {
      name: oneofs[i].name,
      synthetic: synthetic && count == 1,
      field_numbers: oneofs[i].field_numbers,
    }
  }
  // Fill oneof membership.
  for field in fields {
    match field.oneof_index {
      Some(field_oneof) =>
        if field_oneof >= 0 && field_oneof < oneofs.length() {
          let current = oneofs[field_oneof]
          let numbers = current.field_numbers.copy()
          numbers.push(field.number)
          oneofs[field_oneof] = {
            name: current.name,
            synthetic: current.synthetic,
            field_numbers: numbers,
          }
        }
      None => ()
    }
  }
  let required : Array[Int32] = []
  for field in fields {
    if field.cardinality == @reflect.Required {
      required.push(field.number)
    }
  }
  let map_entry_field = match proto.map_entry {
    true => {
      let key = find_field(fields, 1)
      let value = find_field(fields, 2)
      (key, value)
    }
    false => (None, None)
  }
  {
    name: proto.name,
    full_name,
    syntax,
    fields,
    oneofs,
    is_map_entry: proto.map_entry,
    reserved_names: proto.reserved_name,
    reserved_ranges: proto.reserved_range,
    required_numbers: required,
    extension_ranges: proto.extension_range,
    nested_messages: nested,
    nested_enums: enums,
    nested_extensions,
    file_path,
    map_key: map_entry_field.0,
    map_value: map_entry_field.1,
  }
}

///|
fn proto3_optional_of(proto : DescriptorProto, number : Int32) -> Bool {
  for field in proto.field {
    if field.number == number {
      return field.proto3_optional
    }
  }
  false
}

///|
fn find_field(
  fields : Array[@reflect.FieldDescriptor],
  number : Int32,
) -> @reflect.FieldDescriptor? {
  for field in fields {
    if field.number == number {
      return Some(field)
    }
  }
  None
}
