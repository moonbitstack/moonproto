///|
fn collect_type_symbols(
  file : @desc.FileDescriptorProto,
) -> (Array[String], Array[String]) {
  let messages : Array[String] = []
  let enums : Array[String] = []
  for message in file.message_type {
    collect_message_symbols(message, file.package_name, messages, enums)
  }
  for item in file.enum_type {
    enums.push(
      if file.package_name.length() == 0 {
        item.name
      } else {
        file.package_name + "." + item.name
      },
    )
  }
  (messages, enums)
}

///|
fn collect_message_symbols(
  message : @desc.DescriptorProto,
  scope : String,
  messages : Array[String],
  enums : Array[String],
) -> Unit {
  let full = if scope.length() == 0 {
    message.name
  } else {
    scope + "." + message.name
  }
  messages.push(full)
  for nested in message.nested_type {
    collect_message_symbols(nested, full, messages, enums)
  }
  for item in message.enum_type {
    enums.push(full + "." + item.name)
  }
}

///|
fn resolve_name(
  name : String,
  scope : String,
  messages : Array[String],
  enums : Array[String],
) -> (String, Bool) {
  if name.length() > 0 && char_at(name, 0) == '.' {
    let stripped = name[1:].to_owned()
    return (stripped, enums.contains(stripped))
  }
  let mut prefix = scope
  while true {
    let candidate = if prefix.length() == 0 {
      name
    } else {
      prefix + "." + name
    }
    if enums.contains(candidate) {
      return (candidate, true)
    }
    if messages.contains(candidate) {
      return (candidate, false)
    }
    if !prefix.contains(".") {
      break
    }
    prefix = parent_of(prefix)
  }
  if enums.contains(name) {
    return (name, true)
  }
  if messages.contains(name) {
    return (name, false)
  }
  (name, false)
}

///|
fn parent_of(full : String) -> String {
  let mut last = -1
  for i in 0..<full.length() {
    if char_at(full, i) == '.' {
      last = i
    }
  }
  if last < 0 {
    ""
  } else {
    full[:last].to_owned()
  }
}

///|
fn resolve_types(file : @desc.FileDescriptorProto) -> @desc.FileDescriptorProto {
  let (messages, enums) = collect_type_symbols(file)
  let fixed : Array[@desc.DescriptorProto] = []
  for message in file.message_type {
    fixed.push(resolve_message(message, file.package_name, messages, enums))
  }
  { ..file, message_type: fixed, }
}

///|
fn resolve_message(
  message : @desc.DescriptorProto,
  scope : String,
  messages : Array[String],
  enums : Array[String],
) -> @desc.DescriptorProto {
  let full = if scope.length() == 0 {
    message.name
  } else {
    scope + "." + message.name
  }
  let fields : Array[@desc.FieldDescriptorProto] = []
  for field in message.field {
    fields.push(resolve_field(field, full, messages, enums))
  }
  let nested : Array[@desc.DescriptorProto] = []
  for item in message.nested_type {
    nested.push(resolve_message(item, full, messages, enums))
  }
  let extensions : Array[@desc.FieldDescriptorProto] = []
  for field in message.extension {
    extensions.push(resolve_field(field, full, messages, enums))
  }
  { ..message, field: fields, nested_type: nested, extension: extensions, }
}

///|
fn resolve_field(
  field : @desc.FieldDescriptorProto,
  scope : String,
  messages : Array[String],
  enums : Array[String],
) -> @desc.FieldDescriptorProto {
  if field.type_code != 0 {
    return field
  }
  let name = match field.type_name {
    Some(name) => name
    None => return field
  }
  let (resolved, is_enum) = resolve_name(name, scope, messages, enums)
  {
    ..field,
    type_code: if is_enum {
      14
    } else {
      11
    },
    type_name: Some(resolved),
  }
}
