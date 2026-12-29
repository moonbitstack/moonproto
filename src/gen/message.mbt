///|
/// its reflective implementation.
pub fn emit_message(
  message : @reflect.MessageDescriptor,
  prefix : String,
  tag : String,
  naming : Naming,
  buf : Buffer,
) -> Unit raise Refused {
  let name = type_ident(wrapper_name(prefix, message.name))
  let has_extensions = message.extension_ranges.length() > 0
  let plain : Array[@reflect.FieldDescriptor] = []
  for field in message.fields {
    if !in_oneof(field, message) {
      plain.push(field)
    }
  }
  let oneofs : Array[@reflect.OneofDescriptor] = []
  for oneof in message.oneofs {
    if !oneof.synthetic && oneof.field_numbers.length() > 0 {
      oneofs.push(oneof)
    }
  }
  emit_struct(name, plain, oneofs, has_extensions, naming, buf)
  emit_constructor(name, plain, oneofs, has_extensions, naming, buf)
  emit_accessors(message, name, naming, buf)
  emit_oneof_enums(message, name, oneofs, naming, buf)
  emit_json(name, buf)
  emit_reader(message, name, has_extensions, naming, buf)
  emit_message_impl(message, name, tag, has_extensions, naming, buf)
  emit_message_type(name, tag, buf)
}

///|
fn emit_struct(
  name : String,
  plain : Array[@reflect.FieldDescriptor],
  oneofs : Array[@reflect.OneofDescriptor],
  has_extensions : Bool,
  naming : Naming,
  buf : Buffer,
) -> Unit raise Refused {
  buf.write_string_utf8("///|\npub struct " + name + " {\n")
  for field in plain {
    // A repeated or map field is mutated through its container, never
    // reassigned, so it is not `mut`.
    let mutable = !(field.is_map || field.cardinality == @reflect.Repeated)
    buf.write_string_utf8(
      "  " +
      (if mutable { "mut " } else { "" }) +
      field_ident(field.name) +
      " : " +
      slot_text(field, naming) +
      "\n",
    )
  }
  for oneof in oneofs {
    buf.write_string_utf8(
      "  mut " +
      field_ident(oneof.name) +
      " : " +
      oneof_type_name(name, oneof) +
      "\n",
    )
  }
  buf.write_string_utf8("  mut unknown_fields : Bytes\n")
  if has_extensions {
    buf.write_string_utf8(
      "  mut extension_values : Array[(@reflect.FieldDescriptor, @reflect.Value)]\n",
    )
  }
  buf.write_string_utf8("}\n\n")
}

///|
fn emit_constructor(
  name : String,
  plain : Array[@reflect.FieldDescriptor],
  oneofs : Array[@reflect.OneofDescriptor],
  has_extensions : Bool,
  naming : Naming,
  buf : Buffer,
) -> Unit raise Refused {
  buf.write_string_utf8(
    "///|\npub fn " + name + "::new() -> " + name + " {\n  {\n",
  )
  for field in plain {
    buf.write_string_utf8(
      "    " +
      field_ident(field.name) +
      ": " +
      initial_text(field, naming) +
      ",\n",
    )
  }
  for oneof in oneofs {
    buf.write_string_utf8(
      "    " +
      field_ident(oneof.name) +
      ": " +
      oneof_type_name(name, oneof) +
      "::" +
      oneof_empty_variant(oneof) +
      ",\n",
    )
  }
  buf.write_string_utf8("    unknown_fields: b\"\",\n")
  if has_extensions {
    buf.write_string_utf8("    extension_values: [],\n")
  }
  buf.write_string_utf8("  }\n}\n\n")
}

///|
fn initial_text(
  field : @reflect.FieldDescriptor,
  naming : Naming,
) -> String raise Refused {
  if field.is_map {
    "Map([])"
  } else if field.cardinality == @reflect.Repeated {
    "[]"
  } else if field.has_presence || field.kind.is_message() {
    "None"
  } else {
    absent_text(field, naming)
  }
}

///|
/// The typed accessors written code uses: one per field, plus the setter for a
/// field that is not a container.
fn emit_accessors(
  message : @reflect.MessageDescriptor,
  name : String,
  naming : Naming,
  buf : Buffer,
) -> Unit raise Refused {
  for field in message.fields {
    let ident = field_ident(field.name)
    let slot = "self." + ident
    if field.is_map {
      let key = match field.map_key_field {
        Some(key) => key
        None => field
      }
      let value = match field.map_value_field {
        Some(value) => value
        None => field
      }
      buf.write_string_utf8(
        "///|\npub fn " +
        name +
        "::" +
        ident +
        "(self : " +
        name +
        ") -> &@reflect.MapField {\n  @reflect.map_view(" +
        slot +
        ", k => " +
        key_value_text(key) +
        ", k => " +
        key_of_text(key) +
        ", " +
        element_text(value, naming) +
        ")\n}\n\n",
      )
      continue
    }
    if field.cardinality == @reflect.Repeated {
      buf.write_string_utf8(
        "///|\npub fn " +
        name +
        "::" +
        ident +
        "(self : " +
        name +
        ") -> &@reflect.ListField {\n  @reflect.list_view(" +
        slot +
        ", " +
        element_text(field, naming) +
        ")\n}\n\n",
      )
      continue
    }
    if field.kind.is_message() {
      buf.write_string_utf8(
        "///|\npub fn " +
        name +
        "::" +
        ident +
        "(self : " +
        name +
        ") -> @reflect.Value {\n" +
        message_read_text(name, message, field, naming) +
        "}\n\n",
      )
      buf.write_string_utf8(
        "///|\npub fn " +
        name +
        "::set_" +
        ident +
        "(self : " +
        name +
        ", value : @reflect.Value) -> Unit {\n" +
        message_assign_text(name, message, field, naming) +
        "}\n\n",
      )
      continue
    }
    // A scalar, whether or not it is a field_of_oneof of a oneof.
    let ty = scalar_text(field)
    let read = scalar_read_text(message, field, slot, naming)
    buf.write_string_utf8(
      "///|\npub fn " +
      name +
      "::" +
      ident +
      "(self : " +
      name +
      ") -> " +
      ty +
      " {\n" +
      read +
      "}\n\n",
    )
    let body = if in_oneof(field, message) {
      let oneof = message.oneofs[oneof_index_of(field, message).unwrap()]
      let members = members_of(message, oneof)
      "  self." +
      field_ident(oneof.name) +
      " = " +
      oneof_type_name(name, oneof) +
      "::" +
      variant_name(field, members) +
      "(" +
      (if field.kind == @reflect.Enum {
        storage_text(field, naming) + "::of(value)"
      } else {
        "value"
      }) +
      ")\n"
    } else if field.has_presence {
      "  self." +
      ident +
      " = Some(" +
      (if field.kind == @reflect.Enum {
        storage_text(field, naming) + "::of(value)"
      } else {
        "value"
      }) +
      ")\n"
    } else {
      "  self." +
      ident +
      " = " +
      (if field.kind == @reflect.Enum {
        storage_text(field, naming) + "::of(value)"
      } else {
        "value"
      }) +
      "\n"
    }
    buf.write_string_utf8(
      "///|\npub fn " +
      name +
      "::set_" +
      ident +
      "(self : " +
      name +
      ", value : " +
      ty +
      ") -> Unit {\n" +
      body +
      "}\n\n",
    )
  }
}

///|
/// What a scalar accessor reads: the slot itself, the optional wrapper, or the
