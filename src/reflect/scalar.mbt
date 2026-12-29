// The protobuf data model: the field kinds, the value union, and the raw bytes
// of unknown fields. https://protobuf.dev/programming-guides/proto3/

///|
/// The language version a file declares. What reaches the wire is stated by the
/// field descriptors instead: presence, packing and closedness are resolved when
/// the file is built, so an encoder never asks which syntax a field came from.
#derive(Eq)
pub(all) enum Syntax {
  Proto2
  Proto3
  Editions
}

///|
pub extend Syntax with Eq::{equal, not_equal}

///|
pub fn Syntax::code(self : Syntax) -> Int32 {
  match self {
    Proto2 => 2
    Proto3 => 3
    Editions => 4
  }
}

///|
pub fn Syntax::of(code : Int32) -> Syntax? {
  match code {
    2 => Some(Proto2)
    3 => Some(Proto3)
    4 => Some(Editions)
    _ => None
  }
}

///|
/// Whether a field appears zero or one times, exactly once, or any number of
/// times. A map is repeated entries, so its cardinality is `Repeated`;
/// `FieldDescriptor::is_map` separates the two readings.
#derive(Eq)
pub(all) enum Cardinality {
  Optional
  Required
  Repeated
}

///|
pub extend Cardinality with Eq::{equal, not_equal}

///|
pub fn Cardinality::code(self : Cardinality) -> Int32 {
  match self {
    Optional => 1
    Required => 2
    Repeated => 3
  }
}

///|
pub fn Cardinality::of(code : Int32) -> Cardinality? {
  match code {
    1 => Some(Optional)
    2 => Some(Required)
    3 => Some(Repeated)
    _ => None
  }
}

///|
/// The eighteen field kinds, numbered as `descriptor.proto` numbers them. The
/// kind decides the wire type, the JSON form and the storage a generated message
/// uses, so every encoder branches on it rather than on the schema.
#derive(Eq)
pub(all) enum Kind {
  Double
  Float
  Int64
  Uint64
  Int32
  Fixed64
  Fixed32
  Bool
  String
  Group
  Message
  Bytes
  Uint32
  Enum
  Sfixed32
  Sfixed64
  Sint32
  Sint64
}

///|
pub extend Kind with Eq::{equal, not_equal}

///|
/// The `descriptor.proto` number of the kind.
pub fn Kind::code(self : Kind) -> Int32 {
  match self {
    Double => 1
    Float => 2
    Int64 => 3
    Uint64 => 4
    Int32 => 5
    Fixed64 => 6
    Fixed32 => 7
    Bool => 8
    String => 9
    Group => 10
    Message => 11
    Bytes => 12
    Uint32 => 13
    Enum => 14
    Sfixed32 => 15
    Sfixed64 => 16
    Sint32 => 17
    Sint64 => 18
  }
}

///|
/// The kind for a `descriptor.proto` number.
pub fn Kind::of(code : Int32) -> Kind? {
  match code {
    1 => Some(Double)
    2 => Some(Float)
    3 => Some(Int64)
    4 => Some(Uint64)
    5 => Some(Int32)
    6 => Some(Fixed64)
    7 => Some(Fixed32)
    8 => Some(Bool)
    9 => Some(String)
    10 => Some(Group)
    11 => Some(Message)
    12 => Some(Bytes)
    13 => Some(Uint32)
    14 => Some(Enum)
    15 => Some(Sfixed32)
    16 => Some(Sfixed64)
    17 => Some(Sint32)
    18 => Some(Sint64)
    _ => None
  }
}

///|
/// Whether the kind is a number, and so packable when repeated.
pub fn Kind::is_numeric(self : Kind) -> Bool {
  match self {
    String | Bytes | Message | Group => false
    _ => true
  }
}

///|
/// Whether the kind is a message or a group, and so needs a nested message.
pub fn Kind::is_message(self : Kind) -> Bool {
  match self {
    Message | Group => true
    _ => false
  }
}

///|
/// Whether the kind is the enum kind.
pub fn Kind::is_enum(self : Kind) -> Bool {
  self == Enum
}

///|
/// A map key: the six scalar kinds a map field's key may take.
#derive(Eq)
pub(all) enum MapKey {
  Bool(Bool)
  Int32(Int32)
  Int64(Int64)
  Uint32(UInt32)
  Uint64(UInt64)
  String(String)
}

///|
pub extend MapKey with Eq::{equal, not_equal}

///|
/// One field value, tagged with its kind. The kind travels with the value, so a
/// message that keys its values by field number and one that has a struct field
/// per field answer the same questions about it.
///
/// A composite value holds a reference to a list, map or message, so mutation
/// through it is visible to the message that owns it. The accessors abort when
/// the value is not the kind asked for, as an out-of-range index does, and
/// `map_key` refuses a value that is not one of the six key kinds.
pub(all) enum Value {
  Invalid
  Bool(Bool)
  Int32(Int32)
  Int64(Int64)
  Uint32(UInt32)
  Uint64(UInt64)
  Float(@float.Float)
  Double(Double)
  String(String)
  Bytes(Bytes)
  Enum(Int32)
  Message(&Message)
  ListView(&ListField)
  MapView(&MapField)
}

///|
