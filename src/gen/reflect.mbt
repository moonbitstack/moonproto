///|
/// `has` for one field.
fn has_text(
  message : @reflect.MessageDescriptor,
  field : @reflect.FieldDescriptor,
  naming : Naming,
) -> String raise Refused {
  let slot = "self." + field_ident(field.name)
  if field.is_map || field.cardinality == @reflect.Repeated {
    slot + ".length() > 0"
  } else if in_oneof(field, message) {
    let oneof = message.oneofs[oneof_index_of(field, message).unwrap()]
    let variant = variant_name(field, members_of(message, oneof))
    "match self." +
    field_ident(oneof.name) +
    " {\n      " +
    variant +
    "(_) => true\n      _ => false\n    }"
  } else if field.has_presence || field.kind.is_message() {
    "@reflect.is_set(" + slot + ")"
  } else {
    match field.kind {
      Bool => slot
      String | Bytes => slot + ".length() > 0"
      // A zero with no sign is the unset state; negative zero is a value.
      Double | Float => "!@reflect.is_plain_zero(" + slot + ")"
      Enum => slot + ".code() != 0"
      _ => slot + " != " + zero_text(field, naming)
    }
  }
}

///|
/// `clear` for one field.
fn clear_text(
  name : String,
  message : @reflect.MessageDescriptor,
  field : @reflect.FieldDescriptor,
  naming : Naming,
) -> String raise Refused {
  let slot = "self." + field_ident(field.name)
  if field.is_map || field.cardinality == @reflect.Repeated {
    slot + ".clear()"
  } else if in_oneof(field, message) {
    let oneof = message.oneofs[oneof_index_of(field, message).unwrap()]
    "self." +
    field_ident(oneof.name) +
    " = " +
    oneof_type_name(name, oneof) +
    "::" +
    oneof_empty_variant(oneof)
  } else if field.has_presence || field.kind.is_message() {
    slot + " = None"
  } else {
    slot + " = " + zero_text(field, naming)
  }
}

///|
/// `set` for one field, excluding the extension fallback.
fn set_text(
  name : String,
  message : @reflect.MessageDescriptor,
  field : @reflect.FieldDescriptor,
  naming : Naming,
) -> String raise Refused {
  let slot = "self." + field_ident(field.name)
  if field.is_map {
    let key = match field.map_key_field {
      Some(key) => key
      None => field
    }
    let value = match field.map_value_field {
      Some(value) => value
      None => field
    }
    "@reflect.assign_map(" +
    slot +
    ", value.map(), k => " +
    key_of_text(key) +
    ", " +
    element_text(value, naming) +
    ")"
  } else if field.cardinality == @reflect.Repeated {
    "@reflect.assign_list(" +
    slot +
    ", value.list(), " +
    element_text(field, naming) +
    ")"
  } else if field.kind.is_message() {
    message_assign_text(name, message, field, naming)
  } else {
    let typed = from_value(field, "value", naming)
    if in_oneof(field, message) {
      let oneof = message.oneofs[oneof_index_of(field, message).unwrap()]
      let variant = variant_name(field, members_of(message, oneof))
      "self." +
      field_ident(oneof.name) +
      " = " +
      oneof_type_name(name, oneof) +
      "::" +
      variant +
      "(" +
      typed +
      ")"
    } else if field.has_presence {
      slot + " = Some(" + typed + ")"
    } else {
      slot + " = " + typed
    }
  }
}

///|
/// `mutable` for one field: a message child is created in place, everything else
/// is its own view.
fn mutable_text(
  name : String,
  message : @reflect.MessageDescriptor,
  field : @reflect.FieldDescriptor,
  naming : Naming,
) -> String raise Refused {
  let slot = "self." + field_ident(field.name)
  if field.kind.is_message() && in_oneof(field, message) {
    let oneof = message.oneofs[oneof_index_of(field, message).unwrap()]
    let variant = variant_name(field, members_of(message, oneof))
    let choice = oneof_type_name(name, oneof)
    "match self." +
    field_ident(oneof.name) +
    " {\n      " +
    variant +
    "(v) => @reflect.Message(v as &@reflect.Message)\n      _ => {\n        let v = " +
    storage_text(field, naming) +
    "::new()\n        self." +
    field_ident(oneof.name) +
    " = " +
    choice +
    "::" +
    variant +
    "(v)\n        @reflect.Message(v as &@reflect.Message)\n      }\n    }"
  } else {
    "match " +
    slot +
    " {\n      Some(v) => @reflect.Message(v as &@reflect.Message)\n      None => {\n        let v = " +
    storage_text(field, naming) +
    "::new()\n        " +
    slot +
    " = Some(v)\n        @reflect.Message(v as &@reflect.Message)\n      }\n    }"
  }
}

///|
/// Emit the `Message` implementation: every method over the struct's own fields.
fn emit_message_impl(
  message : @reflect.MessageDescriptor,
  name : String,
  tag : String,
  has_extensions : Bool,
  naming : Naming,
  buf : Buffer,
) -> Unit raise Refused {
  buf.write_string_utf8(
    "///|\nlet " +
    descriptor_ident(tag, name) +
    " : @reflect.MessageDescriptor = find_message_" +
    tag +
    "(\"" +
    escape(message.full_name) +
    "\")\n\n",
  )
  buf.write_string_utf8(
    "///|\npub impl @reflect.Message for " +
    name +
    " with fn descriptor(self) -> @reflect.MessageDescriptor {\n  let _ = self\n  " +
    descriptor_ident(tag, name) +
    "\n}\n\n",
  )
  buf.write_string_utf8(
    "///|\npub impl @reflect.Message for " +
    name +
    " with fn message_type(self) -> &@reflect.MessageType {\n  let _ = self\n  " +
    name +
    "Type::new() as &@reflect.MessageType\n}\n\n",
  )
  buf.write_string_utf8(
    "///|\npub impl @reflect.Message for " +
    name +
    " with fn is_valid(self) -> Bool {\n  let _ = self\n  true\n}\n\n",
  )
  buf.write_string_utf8(
    "///|\npub impl @reflect.Message for " +
    name +
    " with fn range(self, f : (@reflect.FieldDescriptor, @reflect.Value) -> Bool) -> Unit {\n  for field in " +
    descriptor_ident(tag, name) +
    ".fields {\n    if @reflect.Message::has(self, field) {\n      if !f(field, @reflect.Message::get(self, field)) {\n        break\n      }\n    }\n  }\n}\n\n",
  )
  buf.write_string_utf8(
    "///|\npub impl @reflect.Message for " +
    name +
    " with fn range_extensions(self, f : (@reflect.FieldDescriptor, @reflect.Value) -> Bool) -> Unit {\n",
  )
  if has_extensions {
    buf.write_string_utf8(
      "  for pair in self.extension_values {\n    if !f(pair.0, pair.1) {\n      break\n    }\n  }\n",
    )
  } else {
    buf.write_string_utf8("  let _ = self\n  let _ = f\n")
  }
  buf.write_string_utf8("}\n\n")
  // has
  buf.write_string_utf8(
    "///|\npub impl @reflect.Message for " +
    name +
    " with fn has(self, field : @reflect.FieldDescriptor) -> Bool {\n  let _ = self\n  match field.number {\n",
  )
  for field in message.fields {
    buf.write_string_utf8(
      "    " +
      field.number.to_string() +
      " => " +
      has_text(message, field, naming) +
      "\n",
    )
  }
  buf.write_string_utf8(
    "    _ => " + extension_has_text(has_extensions) + "\n  }\n}\n\n",
  )
  // clear
  buf.write_string_utf8(
    "///|\npub impl @reflect.Message for " +
    name +
    " with fn clear(self, field : @reflect.FieldDescriptor) -> Unit {\n  let _ = self\n  match field.number {\n",
  )
  for field in message.fields {
    buf.write_string_utf8(
      "    " +
      field.number.to_string() +
      " => " +
      clear_text(name, message, field, naming) +
      "\n",
    )
  }
  buf.write_string_utf8(
    "    _ => " + extension_clear_text(has_extensions) + "\n  }\n}\n\n",
  )
  // get
  buf.write_string_utf8(
    "///|\npub impl @reflect.Message for " +
    name +
    " with fn get(self, field : @reflect.FieldDescriptor) -> @reflect.Value {\n  " +
    name +
    "::read_field(self, field)\n}\n\n",
  )
  // set
  buf.write_string_utf8(
    "///|\npub impl @reflect.Message for " +
    name +
    " with fn set(self, field : @reflect.FieldDescriptor, value : @reflect.Value) -> Unit {\n  let _ = self\n  let _ = value\n  match field.number {\n",
  )
  for field in message.fields {
    buf.write_string_utf8(
      "    " +
      field.number.to_string() +
      " => " +
      set_text(name, message, field, naming) +
      "\n",
    )
  }
  buf.write_string_utf8(
    "    _ => " + extension_set_text(has_extensions) + "\n  }\n}\n\n",
  )
  // mutable
  let message_fields : Array[@reflect.FieldDescriptor] = []
  for field in message.fields {
    if field.kind.is_message() &&
      !field.is_map &&
      field.cardinality != @reflect.Repeated {
      message_fields.push(field)
    }
  }
  buf.write_string_utf8(
    "///|\npub impl @reflect.Message for " +
    name +
    " with fn mutable(self, field : @reflect.FieldDescriptor) -> @reflect.Value {\n  let _ = self\n  match field.number {\n",
  )
  for field in message_fields {
    buf.write_string_utf8(
      "    " +
      field.number.to_string() +
      " => " +
      mutable_text(name, message, field, naming) +
      "\n",
    )
  }
  if has_extensions {
    // An extension is reached through `mutable` when a decoder meets a message
    // body for it; the value has to be registered the way `set` does, or
    // `range_extensions` never sees it.
    buf.write_string_utf8(
      "    _ => {\n      if field.is_extension && !self.has(field) {\n        let value = @reflect.new_field_value(field)\n        self.set(field, value)\n        value\n      } else {\n        " +
      name +
      "::read_field(self, field)\n      }\n    }\n  }\n}\n\n",
    )
  } else {
    buf.write_string_utf8(
      "    _ => " + name + "::read_field(self, field)\n  }\n}\n\n",
    )
  }
  // new_field
  buf.write_string_utf8(
    "///|\npub impl @reflect.Message for " +
    name +
    " with fn new_field(self, field : @reflect.FieldDescriptor) -> @reflect.Value {\n  let _ = self\n  match field.number {\n",
  )
  for field in message_fields {
    buf.write_string_utf8(
      "    " +
      field.number.to_string() +
      " => @reflect.Message((" +
      storage_text(field, naming) +
      "::new() as &@reflect.Message))\n",
    )
  }
  buf.write_string_utf8("    _ => @reflect.new_field_value(field)\n  }\n}\n\n")
  // which_oneof
  buf.write_string_utf8(
    "///|\npub impl @reflect.Message for " +
    name +
    " with fn which_oneof(self, oneof : @reflect.OneofDescriptor) -> Int32? {\n  let _ = self\n  match oneof.name {\n",
  )
  for oneof in message.oneofs {
    let members = members_of(message, oneof)
    if members.length() == 0 {
      continue
    }
    buf.write_string_utf8(
      "    \"" +
      escape(oneof.name) +
      "\" => " +
      which_oneof_text(name, message, oneof) +
      "\n",
    )
  }
  buf.write_string_utf8("    _ => None\n  }\n}\n\n")
  buf.write_string_utf8(
    "///|\npub impl @reflect.Message for " +
    name +
    " with fn get_unknown(self) -> @reflect.RawFields {\n  @reflect.RawFields::from_bytes(self.unknown_fields)\n}\n\n",
  )
  buf.write_string_utf8(
    "///|\npub impl @reflect.Message for " +
    name +
    " with fn set_unknown(self, raw : @reflect.RawFields) -> Unit {\n  self.unknown_fields = raw.bytes()\n}\n\n",
  )
  buf.write_string_utf8(
    "///|\npub extend " +
    name +
    " with @reflect.Message::{descriptor, message_type, is_valid, range, range_extensions, has, clear, get, set, mutable, new_field, which_oneof, get_unknown, set_unknown}\n\n",
  )
  buf.write_string_utf8(
    "///|\npub impl @reflect.Fresh for " +
    name +
    " with fn fresh(_self) -> " +
    name +
    " {\n  " +
    name +
    "::new()\n}\n\n",
  )
  buf.write_string_utf8(
    "///|\npub extend " + name + " with @reflect.Fresh::{fresh}\n\n",
  )
}
