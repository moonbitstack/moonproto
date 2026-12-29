///|
/// variant of the oneof that holds it.
fn scalar_read_text(
  message : @reflect.MessageDescriptor,
  field : @reflect.FieldDescriptor,
  slot : String,
  naming : Naming,
) -> String raise Refused {
  if in_oneof(field, message) {
    let oneof = message.oneofs[oneof_index_of(field, message).unwrap()]
    let members = members_of(message, oneof)
    let variant = variant_name(field, members)
    let fallback = if field.kind == @reflect.Enum {
      enum_default_number(field).to_string()
    } else {
      absent_text(field, naming)
    }
    let read = if field.kind == @reflect.Enum { "v.code()" } else { "v" }
    "  match self." +
    field_ident(oneof.name) +
    " {\n    " +
    variant +
    "(v) => " +
    read +
    "\n    _ => " +
    fallback +
    "\n  }\n"
  } else if field.has_presence {
    if field.kind == @reflect.Enum {
      "  match " +
      slot +
      " {\n    Some(v) => v.code()\n    None => " +
      enum_default_number(field).to_string() +
      "\n  }\n"
    } else {
      "  " + slot + ".unwrap_or(" + absent_text(field, naming) + ")\n"
    }
  } else if field.kind == @reflect.Enum {
    "  " + slot + ".code()\n"
  } else {
    "  " + slot + "\n"
  }
}

///|
/// The accessor type of a scalar field: an enum reads as its number, as it did
/// before the storage became typed.
fn scalar_text(field : @reflect.FieldDescriptor) -> String {
  match field.kind {
    Double | Float => "Double"
    Int64 | Sint64 | Sfixed64 => "Int64"
    Uint64 | Fixed64 => "UInt64"
    Int32 | Sint32 | Sfixed32 => "Int32"
    Uint32 | Fixed32 => "UInt32"
    Bool => "Bool"
    String => "String"
    Bytes => "Bytes"
    Enum => "Int32"
    Message | Group => "@reflect.Value"
  }
}

///|
fn key_value_text(key : @reflect.FieldDescriptor) -> String {
  match key.kind {
    Bool => "@reflect.Bool(k)"
    Int32 | Sint32 | Sfixed32 => "@reflect.Int32(k)"
    Int64 | Sint64 | Sfixed64 => "@reflect.Int64(k)"
    Uint32 | Fixed32 => "@reflect.Uint32(k)"
    Uint64 | Fixed64 => "@reflect.Uint64(k)"
    _ => "@reflect.String(k)"
  }
}

///|
fn key_of_text(key : @reflect.FieldDescriptor) -> String {
  match key.kind {
    Bool => "k.bool()"
    Int32 | Sint32 | Sfixed32 => "k.int().to_int()"
    Int64 | Sint64 | Sfixed64 => "k.int()"
    Uint32 | Fixed32 => "k.uint().to_uint()"
    Uint64 | Fixed64 => "k.uint()"
    _ => "k.string()"
  }
}

///|
/// The body of a message field's accessor, whether the field owns a slot or
/// lives in a oneof.
fn message_read_text(
  name : String,
  message : @reflect.MessageDescriptor,
  field : @reflect.FieldDescriptor,
  naming : Naming,
) -> String raise Refused {
  if in_oneof(field, message) {
    let oneof = message.oneofs[oneof_index_of(field, message).unwrap()]
    let variant = variant_name(field, members_of(message, oneof))
    "  match self." +
    field_ident(oneof.name) +
    " {\n    " +
    oneof_type_name(name, oneof) +
    "::" +
    variant +
    "(v) => @reflect.Message(v as &@reflect.Message)\n    _ => @reflect.Message((" +
    storage_text(field, naming) +
    "::new() as &@reflect.Message))\n  }\n"
  } else {
    message_get_text(field, "self." + field_ident(field.name), naming)
  }
}

///|
/// The body that stores a message value into a field, whether the field owns a
/// slot or lives in a oneof. The value is copied, because the concrete type
/// cannot be recovered from a `Value`.
fn message_assign_text(
  name : String,
  message : @reflect.MessageDescriptor,
  field : @reflect.FieldDescriptor,
  naming : Naming,
) -> String raise Refused {
  if in_oneof(field, message) {
    let oneof = message.oneofs[oneof_index_of(field, message).unwrap()]
    let variant = variant_name(field, members_of(message, oneof))
    "{\n    let source = value.message()\n    let target = " +
    storage_text(field, naming) +
    "::new()\n    @proto.merge(target, source)\n    self." +
    field_ident(oneof.name) +
    " = " +
    oneof_type_name(name, oneof) +
    "::" +
    variant +
    "(target)\n  }\n"
  } else {
    "{\n" +
    message_set_text(field, "self." + field_ident(field.name), naming) +
    "  }\n"
  }
}

///|
/// The body of a message field's accessor: the child, or an empty one.
fn message_get_text(
  field : @reflect.FieldDescriptor,
  slot : String,
  naming : Naming,
) -> String raise Refused {
  "  match " +
  slot +
  " {\n    Some(v) => @reflect.Message(v as &@reflect.Message)\n    None => @reflect.Message((" +
  storage_text(field, naming) +
  "::new() as &@reflect.Message))\n  }\n"
}

///|
/// The body of a message field's setter: the value is copied into a child of the
/// declared type, because the concrete type cannot be recovered from a `Value`.
fn message_set_text(
  field : @reflect.FieldDescriptor,
  slot : String,
  naming : Naming,
) -> String raise Refused {
  "  let source = value.message()\n  let target = " +
  storage_text(field, naming) +
  "::new()\n  @proto.merge(target, source)\n  " +
  slot +
  " = Some(target)\n"
}

///|
fn emit_oneof_enums(
  message : @reflect.MessageDescriptor,
  name : String,
  oneofs : Array[@reflect.OneofDescriptor],
  naming : Naming,
  buf : Buffer,
) -> Unit raise Refused {
  for oneof in oneofs {
    let members = members_of(message, oneof)
    let choice = oneof_type_name(name, oneof)
    let empty = oneof_empty_variant(oneof)
    buf.write_string_utf8("///|\npub(all) enum " + choice + " {\n")
    for field in members {
      // A message and an enum keep their own type inside the variant; a
      // scalar takes the accessor type, so an enum reads as its number.
      let payload = if field.kind.is_message() || field.kind == @reflect.Enum {
        storage_text(field, naming)
      } else {
        scalar_text(field)
      }
      buf.write_string_utf8(
        "  " + variant_name(field, members) + "(" + payload + ")\n",
      )
    }
    buf.write_string_utf8("  " + empty + "\n}\n\n")
    let ident = field_ident(oneof.name)
    buf.write_string_utf8(
      "///|\npub fn " +
      name +
      "::" +
      ident +
      "(self : " +
      name +
      ") -> " +
      choice +
      " {\n  self." +
      ident +
      "\n}\n\n",
    )
    buf.write_string_utf8(
      "///|\npub fn " +
      name +
      "::set_" +
      ident +
      "(self : " +
      name +
      ", value : " +
      choice +
      ") -> Unit {\n  self." +
      ident +
      " = value\n}\n\n",
    )
  }
}

///|
fn emit_json(name : String, buf : Buffer) -> Unit {
  buf.write_string_utf8(
    "///|\npub fn " +
    name +
    "::to_json(self : " +
    name +
    ") -> String raise @json.Refused {\n  @json.encode(self)\n}\n\n",
  )
  buf.write_string_utf8(
    "///|\npub fn " +
    name +
    "::from_json(text : String) -> " +
    name +
    " raise @json.Refused {\n  let message = " +
    name +
    "::new()\n  @json.decode(text, message)\n  message\n}\n\n",
  )
}

///|
/// The reader every other method shares: one match on the field number.
fn emit_reader(
  message : @reflect.MessageDescriptor,
  name : String,
  has_extensions : Bool,
  naming : Naming,
  buf : Buffer,
) -> Unit raise Refused {
  buf.write_string_utf8(
    "///|\nfn " +
    name +
    "::read_field(self : " +
    name +
    ", field : @reflect.FieldDescriptor) -> @reflect.Value {\n  let _ = self\n  match field.number {\n",
  )
  for field in message.fields {
    let slot = "self." + field_ident(field.name)
    let body = if field.is_map {
      let key = match field.map_key_field {
        Some(key) => key
        None => field
      }
      let value = match field.map_value_field {
        Some(value) => value
        None => field
      }
      "@reflect.MapView(@reflect.map_view(" +
      slot +
      ", k => " +
      key_value_text(key) +
      ", k => " +
      key_of_text(key) +
      ", " +
      element_text(value, naming) +
      "))"
    } else if field.cardinality == @reflect.Repeated {
      "@reflect.ListView(@reflect.list_view(" +
      slot +
      ", " +
      element_text(field, naming) +
      "))"
    } else if in_oneof(field, message) {
      let oneof = message.oneofs[oneof_index_of(field, message).unwrap()]
      let variant = variant_name(field, members_of(message, oneof))
      let read = if field.kind.is_message() {
        "@reflect.Message(v as &@reflect.Message)"
      } else {
        to_value(field, "v")
      }
      "match self." +
      field_ident(oneof.name) +
      " {\n      " +
      variant +
      "(v) => " +
      read +
      "\n      _ => @reflect.default_for(field)\n    }"
    } else if field.kind.is_message() {
      "match " +
      slot +
      " {\n      Some(v) => @reflect.Message(v as &@reflect.Message)\n      None => @reflect.Message((" +
      storage_text(field, naming) +
      "::new() as &@reflect.Message))\n    }"
    } else if field.has_presence {
      "match " +
      slot +
      " {\n      Some(v) => " +
      to_value(field, "v") +
      "\n      None => @reflect.default_for(field)\n    }"
    } else {
      to_value(field, slot)
    }
    buf.write_string_utf8(
      "    " + field.number.to_string() + " => " + body + "\n",
    )
  }
  let fallback = if has_extensions {
    "{\n      for pair in self.extension_values {\n        if pair.0.number == field.number {\n          return pair.1\n        }\n      }\n      @reflect.default_for(field)\n    }"
  } else {
    "@reflect.default_for(field)"
  }
  buf.write_string_utf8("    _ => " + fallback + "\n  }\n}\n\n")
}

///|
