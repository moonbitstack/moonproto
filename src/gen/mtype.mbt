///|
fn descriptor_ident(tag : String, name : String) -> String {
  "descriptor_" + tag + "_" + name
}

///|
fn extension_has_text(has_extensions : Bool) -> String {
  if has_extensions {
    "{\n      for pair in self.extension_values {\n        if pair.0.number == field.number {\n          return true\n        }\n      }\n      false\n    }"
  } else {
    "false"
  }
}

///|
fn extension_clear_text(has_extensions : Bool) -> String {
  if has_extensions {
    "{\n      let kept : Array[(@reflect.FieldDescriptor, @reflect.Value)] = []\n      for pair in self.extension_values {\n        if pair.0.number != field.number {\n          kept.push(pair)\n        }\n      }\n      self.extension_values = kept\n    }"
  } else {
    "()"
  }
}

///|
fn extension_set_text(has_extensions : Bool) -> String {
  if has_extensions {
    "{\n      let mut found = false\n      for i in 0..<self.extension_values.length() {\n        if self.extension_values[i].0.number == field.number {\n          self.extension_values[i] = (field, value)\n          found = true\n        }\n      }\n      if !found {\n        self.extension_values.push((field, value))\n      }\n    }"
  } else {
    "()"
  }
}

///|
fn which_oneof_text(
  name : String,
  message : @reflect.MessageDescriptor,
  oneof : @reflect.OneofDescriptor,
) -> String {
  let members = members_of(message, oneof)
  if oneof.synthetic {
    let field = members[0]
    return "if @reflect.is_set(self." +
      field_ident(field.name) +
      ") { Some(" +
      field.number.to_string() +
      ") } else { None }"
  }
  let mut out = "match self." + field_ident(oneof.name) + " {\n"
  for field in members {
    out = out +
      "      " +
      oneof_type_name(name, oneof) +
      "::" +
      variant_name(field, members) +
      "(_) => Some(" +
      field.number.to_string() +
      ")\n"
  }
  out + "      _ => None\n    }"
}

///|
/// Emit the type record: one per message, so an `Any` or a `New` can find the
/// constructor by name.
fn emit_message_type(name : String, tag : String, buf : Buffer) -> Unit {
  buf.write_string_utf8(
    "///|\npub struct " + name + "Type {\n  marker : Unit\n}\n\n",
  )
  buf.write_string_utf8(
    "///|\npub fn " +
    name +
    "Type::new() -> " +
    name +
    "Type {\n  { marker: () }\n}\n\n",
  )
  buf.write_string_utf8(
    "///|\npub impl @reflect.MessageType for " +
    name +
    "Type with fn new_message(_self) -> &@reflect.Message {\n  (" +
    name +
    "::new() as &@reflect.Message)\n}\n\n",
  )
  buf.write_string_utf8(
    "///|\npub impl @reflect.MessageType for " +
    name +
    "Type with fn zero(_self) -> &@reflect.Message {\n  (" +
    name +
    "::new() as &@reflect.Message)\n}\n\n",
  )
  buf.write_string_utf8(
    "///|\npub impl @reflect.MessageType for " +
    name +
    "Type with fn descriptor(_self) -> @reflect.MessageDescriptor {\n  " +
    descriptor_ident(tag, name) +
    "\n}\n\n",
  )
  buf.write_string_utf8(
    "///|\npub extend " +
    name +
    "Type with @reflect.MessageType::{new_message, zero, descriptor}\n\n",
  )
  buf.write_string_utf8(
    "///|\npub let " +
    lower_name(name) +
    "_type : &@reflect.MessageType = (" +
    name +
    "Type::new() as &@reflect.MessageType)\n\n",
  )
}
