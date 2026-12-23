// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Scalar kinds supported by `#proto.message`.
priv enum Scalar {
  Bool
  Int32
  Sint32
  Sfixed32
  Int64
  Sint64
  Sfixed64
  Uint32
  Fixed32
  Uint64
  Fixed64
  Float
  Double
  Str
  Raw
}

///|
/// Base protobuf type of a field.
priv enum Base {
  Scalar(Scalar)
  Message(String)
  Enum(String)
}

///|
/// Cardinality of a `#proto.message` field.
priv enum Card {
  Single
  Optional
  Repeated
  Keyed(Scalar)
}

///|
priv struct FieldSpec {
  name : String
  proto_name : String
  number : Int32
  base : Base
  card : Card
  skipped : Bool
  oneof_index : Int32?
}

///|
priv struct MsgSpec {
  struct_name : String
  proto_name : String
  public : Bool
  fields : Array[FieldSpec]
  oneofs : Array[String]
}

///|
priv struct EnumValSpec {
  ctor : String
  proto_name : String
  number : Int32
}

///|
priv struct EnumSpec {
  enum_name : String
  proto_name : String
  public : Bool
  values : Array[EnumValSpec]
  carrier : String?
}

///|
fn scalar_of(ty : String, wire_override : String?) -> Scalar? raise {
  match wire_override {
    Some(w) =>
      match w {
        "varint" =>
          match ty {
            "Bool" => Some(Bool)
            "Int" | "Int32" => Some(Int32)
            "Int64" => Some(Int64)
            "UInt" | "UInt32" => Some(Uint32)
            "UInt64" => Some(Uint64)
            _ => fail("Refused: wire='varint' incompatible with '" + ty + "'")
          }
        "sint32" => Some(Sint32)
        "sint64" => Some(Sint64)
        "sfixed32" => Some(Sfixed32)
        "sfixed64" => Some(Sfixed64)
        "fixed32" => Some(Fixed32)
        "fixed64" => Some(Fixed64)
        "bytes" =>
          match ty {
            "String" => Some(Str)
            "Bytes" => Some(Raw)
            _ => fail("Refused: wire='bytes' incompatible with '" + ty + "'")
          }
        _ => fail("Refused: unknown protobuf wire override '" + w + "'")
      }
    None =>
      match ty {
        "String" => Some(Str)
        "Bytes" => Some(Raw)
        "Bool" => Some(Bool)
        "Int" | "Int32" => Some(Int32)
        "Int64" => Some(Int64)
        "UInt" | "UInt32" => Some(Uint32)
        "UInt64" => Some(Uint64)
        "Double" => Some(Double)
        "Float" => Some(Float)
        _ => None
      }
  }
}

///|
fn inside(ty : StringView, name : String) -> String? {
  let trimmed = ty.trim(chars=" ")
  let open = name + "["
  if trimmed.has_prefix(open) && trimmed.has_suffix("]") {
    Some(
      trimmed
      .exact_view(start=open.length(), end=trimmed.length() - 1)
      .trim(chars=" ")
      .to_owned(),
    )
  } else {
    None
  }
}

///|
fn split_pair(text : String) -> (String, String)? {
  let chars = text.to_array()
  let mut depth = 0
  for i, c in chars {
    match c {
      '[' | '(' => depth += 1
      ']' | ')' => depth -= 1
      ',' if depth == 0 => {
        let k = String::from_array(chars[:i]).trim(chars=" ").to_owned()
        let v = String::from_array(chars[i + 1:]).trim(chars=" ").to_owned()
        return Some((k, v))
      }
      _ => ()
    }
  }
  None
}

///|
fn resolve_field_type(
  ty : String,
  wire_override : String?,
  messages : Map[String, String],
  enums : Map[String, String],
) -> (Base, Card, String)? raise {
  let trimmed = ty.trim(chars=" ").to_owned()
  let (inner, card) = if trimmed.has_suffix("?") {
    (
      trimmed.exact_view(end=trimmed.length() - 1).trim(chars=" ").to_owned(),
      Optional,
    )
  } else if inside(trimmed, "Option") is Some(t) {
    (t, Optional)
  } else if inside(trimmed, "Array") is Some(t) {
    (t, Repeated)
  } else if inside(trimmed, "Map") is Some(kv) {
    if wire_override is Some(_) {
      fail("Refused: wire= override is not supported on Map fields")
    }
    guard split_pair(kv) is Some((k, v)) &&
      scalar_of(k, None) is Some(key) &&
      key is (Str | Bool | Int32 | Int64 | Uint32 | Uint64) else {
      return None
    }
    (v, Keyed(key))
  } else {
    (trimmed, Single)
  }
  let base = match scalar_of(inner, wire_override) {
    Some(s) => Scalar(s)
    None if messages.contains(inner) => Message(inner)
    None if enums.contains(inner) => Enum(inner)
    None => return None
  }
  Some((base, card, inner))
}

///|
fn scalar_type_code(s : Scalar) -> Int32 {
  match s {
    Double => 1
    Float => 2
    Int64 => 3
    Uint64 => 4
    Int32 => 5
    Fixed64 => 6
    Fixed32 => 7
    Bool => 8
    Str => 9
    Raw => 12
    Uint32 => 13
    Sfixed32 => 15
    Sfixed64 => 16
    Sint32 => 17
    Sint64 => 18
  }
}

///|
fn base_type_code(base : Base) -> Int32 {
  match base {
    Scalar(s) => scalar_type_code(s)
    Message(_) => 11
    Enum(_) => 14
  }
}

///|
fn base_zero_expr(base : Base) -> String {
  match base {
    Scalar(Str) => "\"\""
    Scalar(Raw) => "b\"\""
    Scalar(Bool) => "false"
    Scalar(Int32 | Sint32 | Sfixed32) => "0"
    Scalar(Int64 | Sint64 | Sfixed64) => "0L"
    Scalar(Uint32 | Fixed32) => "0U"
    Scalar(Uint64 | Fixed64) => "0UL"
    Scalar(Double) => "0.0"
    Scalar(Float) => "(0.0 : Float)"
    Message(m) => "\{m}::new()"
    Enum(e) => "\{e}::of(0)"
  }
}

///|
fn base_to_value(base : Base, expr : String) -> String {
  match base {
    Scalar(Bool) => "@reflect.Bool(\{expr})"
    Scalar(Int32 | Sint32 | Sfixed32) => "@reflect.Int32(\{expr})"
    Scalar(Int64 | Sint64 | Sfixed64) => "@reflect.Int64(\{expr})"
    Scalar(Uint32 | Fixed32) => "@reflect.Uint32(\{expr})"
    Scalar(Uint64 | Fixed64) => "@reflect.Uint64(\{expr})"
    Scalar(Float) => "@reflect.Float(\{expr})"
    Scalar(Double) => "@reflect.Double(\{expr})"
    Scalar(Str) => "@reflect.String(\{expr})"
    Scalar(Raw) => "@reflect.Bytes(\{expr})"
    Enum(_) => "@reflect.Enum(\{expr}.code())"
    Message(_) => "@reflect.Message(\{expr} as &@reflect.Message)"
  }
}

///|
fn base_from_value(base : Base, expr : String) -> String {
  match base {
    Scalar(Bool) => "\{expr}.bool()"
    Scalar(Int32 | Sint32 | Sfixed32) => "\{expr}.int().to_int()"
    Scalar(Int64 | Sint64 | Sfixed64) => "\{expr}.int()"
    Scalar(Uint32 | Fixed32) => "\{expr}.uint().to_uint()"
    Scalar(Uint64 | Fixed64) => "\{expr}.uint()"
    Scalar(Float) => "\{expr}.float().to_float()"
    Scalar(Double) => "\{expr}.float()"
    Scalar(Str) => "\{expr}.string()"
    Scalar(Raw) => "\{expr}.bytes()"
    Enum(e) => "\{e}::of(\{expr}.enum_number())"
    Message(_) => expr
  }
}

///|
fn scalar_key_to_mapkey(key : Scalar, expr : String) -> String {
  match key {
    Bool => "@reflect.MapKey::Bool(\{expr})"
    Int32 | Sint32 | Sfixed32 => "@reflect.MapKey::Int32(\{expr})"
    Int64 | Sint64 | Sfixed64 => "@reflect.MapKey::Int64(\{expr})"
    Uint32 | Fixed32 => "@reflect.MapKey::Uint32(\{expr})"
    Uint64 | Fixed64 => "@reflect.MapKey::Uint64(\{expr})"
    Str => "@reflect.MapKey::String(\{expr})"
    _ => "@reflect.MapKey::String(\{expr})"
  }
}

///|
fn scalar_mapkey_to_key(key : Scalar, expr : String) -> String {
  match key {
    Bool => "\{expr}.bool()"
    Int32 | Sint32 | Sfixed32 => "\{expr}.int().to_int()"
    Int64 | Sint64 | Sfixed64 => "\{expr}.int()"
    Uint32 | Fixed32 => "\{expr}.uint().to_uint()"
    Uint64 | Fixed64 => "\{expr}.uint()"
    Str => "\{expr}.string()"
    _ => "\{expr}.string()"
  }
}

///|
fn parent_of(proto : String) -> String? {
  match proto.rev_find(".") {
    Some(i) => Some(proto.exact_view(end=i).to_owned())
    None => None
  }
}

///|
fn simple_of(proto : String) -> String {
  match proto.rev_find(".") {
    Some(i) => proto.exact_view(start=i + 1).to_owned()
    None => proto
  }
}

///|
fn pascal(name : String) -> String {
  let out = StringBuilder()
  let mut up = true
  for c in name {
    if c == '_' {
      up = true
    } else {
      out.write_char(if up { c.to_ascii_uppercase() } else { c })
      up = false
    }
  }
  out.to_string()
}

///|
fn upper_snake(name : String) -> String {
  let chars = name.to_array()
  let out = StringBuilder()
  for i, c in chars {
    if i > 0 && c.is_ascii_uppercase() {
      let before = chars[i - 1]
      let after_lower = i + 1 < chars.length() &&
        chars[i + 1].is_ascii_lowercase()
      if before.is_ascii_lowercase() ||
        before.is_ascii_digit() ||
        (before.is_ascii_uppercase() && after_lower) {
        out.write_char('_')
      }
    }
    out.write_char(c.to_ascii_uppercase())
  }
  out.to_string()
}

///|
fn quoted(text : String) -> String {
  @quote.string(text).to_string()
}

///|
fn full_name(pkg : String, proto : String) -> String {
  if pkg.length() > 0 {
    "." + pkg + "." + proto
  } else {
    "." + proto
  }
}

///|
fn base_type_name(
  base : Base,
  pkg : String,
  messages : Map[String, String],
  enums : Map[String, String],
) -> String? {
  match base {
    Scalar(_) => None
    Message(m) => Some(full_name(pkg, messages[m]))
    Enum(e) => Some(full_name(pkg, enums[e]))
  }
}
