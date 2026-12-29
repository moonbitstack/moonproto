// Emitting one message: a struct with the fields the proto declares, the typed
// accessors over them, and the reflective view the encoders see.
//
// The struct is the storage. `has`, `get`, `set`, `clear` and `mutable` match on
// the field number and read or write the named field, so reaching a value never
// walks a descriptor.

///|
/// The MoonBit type a field is stored in: the scalar as it is, an enum as the
/// generated enum, a message as the generated struct.
fn storage_text(
  field : @reflect.FieldDescriptor,
  naming : Naming,
) -> String raise Refused {
  match field.kind {
    Double | Float => "Double"
    Int64 | Sint64 | Sfixed64 => "Int64"
    Uint64 | Fixed64 => "UInt64"
    Int32 | Sint32 | Sfixed32 => "Int32"
    Uint32 | Fixed32 => "UInt32"
    Bool => "Bool"
    String => "String"
    Bytes => "Bytes"
    Enum =>
      match field.enum_type {
        Some(name) => naming.type_name(name)
        None => "Int32"
      }
    Message | Group =>
      match field.message_type {
        Some(name) => naming.type_name(name)
        None => "Int32"
      }
  }
}

///|
/// The storage type of one field: the optional wrapper presence adds, or the
/// container a repeated or map field is held in.
fn slot_text(
  field : @reflect.FieldDescriptor,
  naming : Naming,
) -> String raise Refused {
  if field.is_map {
    let key = match field.map_key_field {
      Some(key) => storage_text(key, naming)
      None => "String"
    }
    let value = match field.map_value_field {
      Some(value) => storage_text(value, naming)
      None => "String"
    }
    "Map[" + key + ", " + value + "]"
  } else if field.cardinality == @reflect.Repeated {
    "Array[" + storage_text(field, naming) + "]"
  } else if field.kind.is_message() || field.has_presence {
    storage_text(field, naming) + "?"
  } else {
    storage_text(field, naming)
  }
}

///|
/// A `Value` expression for a storage expression.
fn to_value(field : @reflect.FieldDescriptor, expr : String) -> String {
  match field.kind {
    Double => "@reflect.Double(" + expr + ")"
    Float => "@reflect.float_value(" + expr + ")"
    Int64 | Sint64 | Sfixed64 => "@reflect.Int64(" + expr + ")"
    Uint64 | Fixed64 => "@reflect.Uint64(" + expr + ")"
    Int32 | Sint32 | Sfixed32 => "@reflect.Int32(" + expr + ")"
    Uint32 | Fixed32 => "@reflect.Uint32(" + expr + ")"
    Bool => "@reflect.Bool(" + expr + ")"
    String => "@reflect.String(" + expr + ")"
    Bytes => "@reflect.Bytes(" + expr + ")"
    Enum => "@reflect.Enum(" + expr + ".code())"
    Message | Group => "@reflect.Message(" + expr + " as &@reflect.Message)"
  }
}

///|
/// A storage expression for a `Value` expression.
fn from_value(
  field : @reflect.FieldDescriptor,
  expr : String,
  naming : Naming,
) -> String raise Refused {
  match field.kind {
    Double | Float => expr + ".float()"
    Int64 | Sint64 | Sfixed64 => expr + ".int()"
    Uint64 | Fixed64 => expr + ".uint()"
    Int32 | Sint32 | Sfixed32 => expr + ".int().to_int()"
    Uint32 | Fixed32 => expr + ".uint().to_uint()"
    Bool => expr + ".bool()"
    String => expr + ".string()"
    Bytes => expr + ".bytes()"
    Enum => storage_text(field, naming) + "::of(" + expr + ".enum_number())"
    Message | Group => expr
  }
}

///|
/// The zero of a field's kind as a storage expression.
fn zero_text(
  field : @reflect.FieldDescriptor,
  naming : Naming,
) -> String raise Refused {
  match field.kind {
    Double | Float => "0.0"
    Int64 | Sint64 | Sfixed64 => "0L"
    Uint64 | Fixed64 => "0UL"
    Int32 | Sint32 | Sfixed32 => "0"
    Uint32 | Fixed32 => "0U"
    Bool => "false"
    String => "\"\""
    Bytes => "b\"\""
    Enum => storage_text(field, naming) + "::of(0)"
    Message | Group => "None"
  }
}

///|
/// The enum number an absent enum field reads as.
fn enum_default_number(field : @reflect.FieldDescriptor) -> Int32 {
  if field.has_default {
    match field.default_value {
      Enum(number) => return number
      _ => ()
    }
  }
  0
}

///|
/// The value an absent scalar field reads as: the declared default when there is
/// one, the kind's zero otherwise.
fn absent_text(
  field : @reflect.FieldDescriptor,
  naming : Naming,
) -> String raise Refused {
  if field.has_default {
    match literal_text(field, naming) {
      Some(text) => return text
      None => ()
    }
  }
  zero_text(field, naming)
}

///|
/// A declared default as a MoonBit literal, or `None` when it has no literal
/// spelling here (an infinity, for one).
fn literal_text(
  field : @reflect.FieldDescriptor,
  naming : Naming,
) -> String? raise Refused {
  match field.default_value {
    Bool(v) => Some(if v { "true" } else { "false" })
    Int32(v) => Some(v.to_string())
    Int64(v) => Some(v.to_string() + "L")
    Uint32(v) => Some(v.to_string() + "U")
    Uint64(v) => Some(v.to_string() + "UL")
    Double(v) =>
      if v.is_nan() || v.is_inf() {
        None
      } else {
        Some(v.to_string())
      }
    String(v) => Some("\"" + escape(v) + "\"")
    Bytes(v) => Some(bytes_literal(v))
    Enum(v) => Some(storage_text(field, naming) + "::of(" + v.to_string() + ")")
    _ => None
  }
}

///|
fn bytes_literal(value : Bytes) -> String {
  let out = Buffer()
  for i in 0..<value.length() {
    let byte = value[i].to_int()
    out.write_string_utf8("\\x" + hex_digit(byte >> 4) + hex_digit(byte & 0xF))
  }
  "b\"" + utf8_of(out.to_bytes()) + "\""
}

///|
fn hex_digit(value : Int32) -> String {
  let digits : Array[String] = [
    "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "a", "b", "c", "d", "e", "f",
  ]
  if value >= 0 && value < 16 {
    digits[value]
  } else {
    "0"
  }
}

///|
/// Whether a field is stored in a oneof's enum rather than in a slot of its own.
fn in_oneof(
  field : @reflect.FieldDescriptor,
  message : @reflect.MessageDescriptor,
) -> Bool {
  match field.oneof_index {
    Some(index) =>
      index >= 0 &&
      index < message.oneofs.length() &&
      !message.oneofs[index].synthetic
    None => false
  }
}

///|
fn oneof_index_of(
  field : @reflect.FieldDescriptor,
  message : @reflect.MessageDescriptor,
) -> Int32? {
  match field.oneof_index {
    Some(index) =>
      if index >= 0 && index < message.oneofs.length() {
        Some(index)
      } else {
        None
      }
    None => None
  }
}

///|
/// The variant name of a field inside its oneof's enum.
fn variant_name(
  field : @reflect.FieldDescriptor,
  members : Array[@reflect.FieldDescriptor],
) -> String {
  let taken : Array[String] = []
  for field_of_oneof in members {
    let mut name = upper_first(field_of_oneof.name)
    let mut index = 1
    while taken.contains(name) {
      name = upper_first(field_of_oneof.name) + index.to_string()
      index = index + 1
    }
    if field_of_oneof.number == field.number {
      return name
    }
    taken.push(name)
  }
  upper_first(field.name)
}

///|
fn oneof_type_name(name : String, oneof : @reflect.OneofDescriptor) -> String {
  name + "_" + upper_first(oneof.name)
}

///|
fn oneof_empty_variant(oneof : @reflect.OneofDescriptor) -> String {
  "No" + upper_first(oneof.name)
}

///|
fn members_of(
  message : @reflect.MessageDescriptor,
  oneof : @reflect.OneofDescriptor,
) -> Array[@reflect.FieldDescriptor] {
  let members : Array[@reflect.FieldDescriptor] = []
  for number in oneof.field_numbers {
    match message.field_by_number(number) {
      Some(field) => members.push(field)
      None => ()
    }
  }
  members
}

///|
/// The element of a repeated field or a map value: how one element moves
/// between its typed form and a `Value`.
fn element_text(
  field : @reflect.FieldDescriptor,
  naming : Naming,
) -> String raise Refused {
  if field.kind.is_message() {
    let child = storage_text(field, naming)
    "@reflect.message_element(v => @reflect.Message(v as &@reflect.Message), " +
    "() => " +
    child +
    "::new(), (v, m) => @proto.merge(v, m))"
  } else {
    "@reflect.scalar_element(v => " +
    to_value(field, "v") +
    ", v => " +
    from_value(field, "v", naming) +
    ", () => " +
    zero_text(field, naming) +
    ")"
  }
}

///|
/// Emit one message: the struct, its constructor, its accessors, its oneofs and
