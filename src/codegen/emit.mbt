// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn emit_field_proto_expr(
  name : String,
  number : Int32,
  label : Int32,
  type_code : Int32,
  type_name : String?,
  oneof_index : Int32?,
  proto3_optional : Bool,
) -> String {
  let tn = match type_name {
    Some(n) => "Some(\{quoted(n)})"
    None => "None"
  }
  let oi = match oneof_index {
    Some(i) => "Some(\{i})"
    None => "None"
  }
  "@desc.FieldDescriptorProto::{ name: \{quoted(name)}, number: \{number}, label: \{label}, type_code: \{type_code}, type_name: \{tn}, json_name: None, default_value: None, oneof_index: \{oi}, proto3_optional: \{proto3_optional}, packed_off: false, extendee: None, features: @desc.features_auto, options: [] }"
}

///|
fn emit_enum_proto_expr(spec : EnumSpec) -> String {
  let vals = spec.values.map(v => {
    "@desc.EnumValueDescriptorProto::{ name: \{quoted(v.proto_name)}, number: \{v.number} }"
  })
  "@desc.EnumDescriptorProto::{ name: \{quoted(simple_of(spec.proto_name))}, value: [\{vals.join(", ")}], features: @desc.features_auto, options: [] }"
}

///|
fn emit_message_proto_expr(
  spec : MsgSpec,
  pkg : String,
  all_msgs : Array[MsgSpec],
  all_enums : Array[EnumSpec],
  msg_names : Map[String, String],
  enum_names : Map[String, String],
) -> String {
  let fields : Array[String] = []
  let entries : Array[String] = []
  for f in spec.fields {
    if f.skipped {
      continue
    }
    match f.card {
      Keyed(key) => {
        let entry_name = pascal(f.proto_name) + "Entry"
        let k_field = emit_field_proto_expr(
          "key",
          1,
          1,
          scalar_type_code(key),
          None,
          None,
          false,
        )
        let v_tn = base_type_name(f.base, pkg, msg_names, enum_names)
        let v_field = emit_field_proto_expr(
          "value",
          2,
          1,
          base_type_code(f.base),
          v_tn,
          None,
          false,
        )
        entries.push(
          "@desc.DescriptorProto::{ name: \{quoted(entry_name)}, field: [\{k_field}, \{v_field}], nested_type: [], enum_type: [], extension: [], oneof_decl: [], reserved_range: [], reserved_name: [], extension_range: [], map_entry: true, features: @desc.features_auto, options: [] }",
        )
        let entry_full = full_name(pkg, spec.proto_name) + "." + entry_name
        fields.push(
          emit_field_proto_expr(
            f.proto_name,
            f.number,
            3,
            11,
            Some(entry_full),
            None,
            false,
          ),
        )
      }
      Repeated => {
        let tn = base_type_name(f.base, pkg, msg_names, enum_names)
        fields.push(
          emit_field_proto_expr(
            f.proto_name,
            f.number,
            3,
            base_type_code(f.base),
            tn,
            None,
            false,
          ),
        )
      }
      Optional => {
        let tn = base_type_name(f.base, pkg, msg_names, enum_names)
        fields.push(
          emit_field_proto_expr(
            f.proto_name,
            f.number,
            1,
            base_type_code(f.base),
            tn,
            f.oneof_index,
            true,
          ),
        )
      }
      Single => {
        let tn = base_type_name(f.base, pkg, msg_names, enum_names)
        fields.push(
          emit_field_proto_expr(
            f.proto_name,
            f.number,
            1,
            base_type_code(f.base),
            tn,
            None,
            false,
          ),
        )
      }
    }
  }
  let nested : Array[String] = entries.copy()
  for m in all_msgs {
    if parent_of(m.proto_name) == Some(spec.proto_name) {
      nested.push(
        emit_message_proto_expr(
          m, pkg, all_msgs, all_enums, msg_names, enum_names,
        ),
      )
    }
  }
  let enums : Array[String] = []
  for e in all_enums {
    if parent_of(e.proto_name) == Some(spec.proto_name) {
      enums.push(emit_enum_proto_expr(e))
    }
  }
  let oneofs = spec.oneofs.map(o => {
    "@desc.OneofDescriptorProto::{ name: \{quoted(o)} }"
  })
  "@desc.DescriptorProto::{ name: \{quoted(simple_of(spec.proto_name))}, field: [\{fields.join(", ")}], nested_type: [\{nested.join(", ")}], enum_type: [\{enums.join(", ")}], extension: [], oneof_decl: [\{oneofs.join(", ")}], reserved_range: [], reserved_name: [], extension_range: [], map_entry: false, features: @desc.features_auto, options: [] }"
}

///|
fn element_expr(base : Base) -> String {
  match base {
    Message(m) =>
      "@reflect.message_element(v => @reflect.Message(v as &@reflect.Message), () => \{m}::new(), (v, m) => @proto.merge(v, m))"
    _ =>
      "@reflect.scalar_element(v => \{base_to_value(base, "v")}, v => \{base_from_value(base, "v")}, () => \{base_zero_expr(base)})"
  }
}

///|
fn emit_enum_impl(spec : EnumSpec) -> String {
  let vis = if spec.public { "pub " } else { "" }
  let name = spec.enum_name
  let codes = spec.values.map(v => "    \{v.ctor} => \{v.number}")
  let ofs = spec.values.map(v => "    \{v.number} => \{v.ctor}")
  match spec.carrier {
    Some(k) => {
      codes.push("    \{k}(n) => n")
      ofs.push("    n => \{k}(n)")
    }
    None => if spec.values is [first, ..] { ofs.push("    _ => \{first.ctor}") }
  }
  (
    $|///|
    $|\{vis}fn \{name}::code(self : \{name}) -> Int32 {
    $|  match self {
    $|\{codes.join("\n")}
    $|  }
    $|}
    $|
    $|///|
    $|\{vis}fn \{name}::of(n : Int32) -> \{name} {
    $|  match n {
    $|\{ofs.join("\n")}
    $|  }
    $|}
  )
}

///|
fn emit_has_expr(f : FieldSpec) -> String {
  let self_f = "self.\{f.name}"
  match f.card {
    Repeated => "!\{self_f}.is_empty()"
    Keyed(_) => "!\{self_f}.is_empty()"
    Optional => "@reflect.is_set(\{self_f})"
    Single =>
      match f.base {
        Scalar(Bool) => self_f
        Scalar(Int32 | Sint32 | Sfixed32) => "\{self_f} != 0"
        Scalar(Int64 | Sint64 | Sfixed64) => "\{self_f} != 0L"
        Scalar(Uint32 | Fixed32) => "\{self_f} != 0U"
        Scalar(Uint64 | Fixed64) => "\{self_f} != 0UL"
        Scalar(Float) => "!@reflect.is_plain_zero(\{self_f}.to_double())"
        Scalar(Double) => "!@reflect.is_plain_zero(\{self_f})"
        Scalar(Str) => "\{self_f}.length() > 0"
        Scalar(Raw) => "\{self_f}.length() > 0"
        Enum(_) => "\{self_f}.code() != 0"
        Message(_) => "@proto.size(\{self_f}) > 0"
      }
  }
}

///|
fn emit_clear_stmt(f : FieldSpec) -> String {
  let self_f = "self.\{f.name}"
  match f.card {
    Repeated => "\{self_f}.clear()"
    Keyed(_) => "\{self_f}.clear()"
    Optional => "\{self_f} = None"
    Single => "\{self_f} = \{base_zero_expr(f.base)}"
  }
}

///|
fn emit_get_expr(f : FieldSpec) -> String {
  let self_f = "self.\{f.name}"
  match f.card {
    Repeated =>
      "@reflect.ListView(@reflect.list_view(\{self_f}, \{element_expr(f.base)}))"
    Keyed(key) =>
      "@reflect.MapView(@reflect.map_view(\{self_f}, k => \{scalar_key_to_mapkey(key, "k")}, k => \{scalar_mapkey_to_key(key, "k")}, \{element_expr(f.base)}))"
    Optional =>
      "match \{self_f} { Some(v) => \{base_to_value(f.base, "v")}; None => @reflect.default_for(field) }"
    Single => base_to_value(f.base, self_f)
  }
}

///|
fn emit_set_stmt(f : FieldSpec) -> String {
  let self_f = "self.\{f.name}"
  match f.card {
    Repeated =>
      "@reflect.assign_list(\{self_f}, value.list(), \{element_expr(f.base)})"
    Keyed(key) =>
      "@reflect.assign_map(\{self_f}, value.map(), k => \{scalar_mapkey_to_key(key, "k")}, \{element_expr(f.base)})"
    Optional =>
      match f.base {
        Message(m) =>
          "{ if value.is_valid() { let msg = \{m}::new(); @proto.merge(msg, value.message()); \{self_f} = Some(msg) } else { \{self_f} = None } }"
        _ =>
          "{ if value.is_valid() { \{self_f} = Some(\{base_from_value(f.base, "value")}) } else { \{self_f} = None } }"
      }
    Single =>
      match f.base {
        Message(m) =>
          "{ let msg = \{m}::new(); @proto.merge(msg, value.message()); \{self_f} = msg }"
        _ => "\{self_f} = \{base_from_value(f.base, "value")}"
      }
  }
}

///|
fn emit_new_field_expr(f : FieldSpec) -> String {
  match f.card {
    Single | Optional =>
      match f.base {
        Message(m) => "@reflect.Message(\{m}::new() as &@reflect.Message)"
        _ => "@reflect.new_field_value(field)"
      }
    _ => "@reflect.new_field_value(field)"
  }
}

///|
fn emit_mutable_stmt(f : FieldSpec) -> String {
  let self_f = "self.\{f.name}"
  match f.card {
    Optional =>
      match f.base {
        Message(m) =>
          "match \{self_f} { Some(v) => @reflect.Message(v as &@reflect.Message); None => { let msg = \{m}::new(); \{self_f} = Some(msg); @reflect.Message(msg as &@reflect.Message) } }"
        _ => "read_field(self, field)"
      }
    Single =>
      match f.base {
        Message(_) => "@reflect.Message(\{self_f} as &@reflect.Message)"
        _ => "read_field(self, field)"
      }
    _ => "read_field(self, field)"
  }
}

///|
fn emit_default_init(f : FieldSpec) -> String {
  if f.skipped {
    return "Default::default()"
  }
  match f.card {
    Repeated => "[]"
    Keyed(_) => "Map([])"
    Optional => "None"
    Single => base_zero_expr(f.base)
  }
}

///|
fn emit_message_impl(spec : MsgSpec, pkg : String) -> String {
  let vis = if spec.public { "pub " } else { "" }
  let name = spec.struct_name
  let desc_name = "proto_desc_\{name}"
  let full = if pkg.length() > 0 {
    pkg + "." + spec.proto_name
  } else {
    spec.proto_name
  }
  let active = spec.fields.filter(f => !f.skipped)
  let inits = spec.fields.map(f => "\{f.name}: \{emit_default_init(f)}")
  let has_arms = active.map(f => "    \{f.number} => \{emit_has_expr(f)}")
  let clear_arms = active.map(f => "    \{f.number} => \{emit_clear_stmt(f)}")
  let get_arms = active.map(f => "    \{f.number} => \{emit_get_expr(f)}")
  let set_arms = active.map(f => "    \{f.number} => \{emit_set_stmt(f)}")
  let mut_arms : Array[String] = []
  let new_arms : Array[String] = []
  for f in active {
    if f.base is Message(_) && f.card is (Single | Optional) {
      mut_arms.push("    \{f.number} => \{emit_mutable_stmt(f)}")
      new_arms.push("    \{f.number} => \{emit_new_field_expr(f)}")
    }
  }
  let oneof_arms : Array[String] = []
  for f in active {
    if f.card is Optional &&
      f.oneof_index is Some(idx) &&
      idx < spec.oneofs.length() {
      let oname = spec.oneofs[idx]
      oneof_arms.push(
        "    \{quoted(oname)} => if @reflect.is_set(self.\{f.name}) { Some(\{f.number}) } else { None }",
      )
    }
  }
  let type_name = "\{name}Type"
  (
    $|let \{desc_name} : @reflect.MessageDescriptor = proto_find_message(\{quoted(full)})
    $|
    $|///|
    $|\{vis}fn \{name}::new() -> \{name} {
    $|  { \{inits.join(", ")} }
    $|}
    $|
    $|///|
    $|\{vis}struct \{type_name} {
    $|  marker : Unit
    $|}
    $|
    $|///|
    $|\{vis}fn \{type_name}::new() -> \{type_name} {
    $|  { marker: () }
    $|}
    $|
    $|///|
    $|\{vis}impl @reflect.MessageType for \{type_name} with fn new_message(_self) -> &@reflect.Message {
    $|  (\{name}::new() as &@reflect.Message)
    $|}
    $|
    $|///|
    $|\{vis}impl @reflect.MessageType for \{type_name} with fn zero(_self) -> &@reflect.Message {
    $|  (\{name}::new() as &@reflect.Message)
    $|}
    $|
    $|///|
    $|\{vis}impl @reflect.MessageType for \{type_name} with fn descriptor(_self) -> @reflect.MessageDescriptor {
    $|  \{desc_name}
    $|}
    $|
    $|///|
    $|\{vis}extend \{type_name} with @reflect.MessageType::{new_message, zero, descriptor}
    $|
    $|///|
    $|\{vis}impl @reflect.Message for \{name} with fn descriptor(_self) -> @reflect.MessageDescriptor {
    $|  \{desc_name}
    $|}
    $|
    $|///|
    $|\{vis}impl @reflect.Message for \{name} with fn message_type(_self) -> &@reflect.MessageType {
    $|  (\{type_name}::new() as &@reflect.MessageType)
    $|}
    $|
    $|///|
    $|\{vis}impl @reflect.Message for \{name} with fn is_valid(_self) -> Bool {
    $|  true
    $|}
    $|
    $|///|
    $|\{vis}impl @reflect.Message for \{name} with fn range(self, visit : (@reflect.FieldDescriptor, @reflect.Value) -> Bool) -> Unit {
    $|  for field in \{desc_name}.fields {
    $|    if self.has(field) {
    $|      if !visit(field, self.get(field)) {
    $|        return
    $|      }
    $|    }
    $|  }
    $|}
    $|
    $|///|
    $|\{vis}impl @reflect.Message for \{name} with fn range_extensions(_self, _visit : (@reflect.FieldDescriptor, @reflect.Value) -> Bool) -> Unit {
    $|  ()
    $|}
    $|
    $|///|
    $|\{vis}impl @reflect.Message for \{name} with fn has(self, field : @reflect.FieldDescriptor) -> Bool {
    $|  let _ = self
    $|  match field.number {
    $|\{has_arms.join("\n")}
    $|    _ => false
    $|  }
    $|}
    $|
    $|///|
    $|\{vis}impl @reflect.Message for \{name} with fn clear(self, field : @reflect.FieldDescriptor) -> Unit {
    $|  let _ = self
    $|  match field.number {
    $|\{clear_arms.join("\n")}
    $|    _ => ()
    $|  }
    $|}
    $|
    $|///|
    $|\{vis}impl @reflect.Message for \{name} with fn get(self, field : @reflect.FieldDescriptor) -> @reflect.Value {
    $|  let _ = self
    $|  match field.number {
    $|\{get_arms.join("\n")}
    $|    _ => @reflect.invalid
    $|  }
    $|}
    $|
    $|///|
    $|\{vis}impl @reflect.Message for \{name} with fn set(self, field : @reflect.FieldDescriptor, value : @reflect.Value) -> Unit {
    $|  let _ = self
    $|  let _ = value
    $|  match field.number {
    $|\{set_arms.join("\n")}
    $|    _ => ()
    $|  }
    $|}
    $|
    $|///|
    $|\{vis}impl @reflect.Message for \{name} with fn mutable(self, field : @reflect.FieldDescriptor) -> @reflect.Value {
    $|  let read_field = (m : \{name}, fd : @reflect.FieldDescriptor) => m.get(fd)
    $|  let _ = self
    $|  match field.number {
    $|\{mut_arms.join("\n")}
    $|    _ => read_field(self, field)
    $|  }
    $|}
    $|
    $|///|
    $|\{vis}impl @reflect.Message for \{name} with fn new_field(_self, field : @reflect.FieldDescriptor) -> @reflect.Value {
    $|  match field.number {
    $|\{new_arms.join("\n")}
    $|    _ => @reflect.new_field_value(field)
    $|  }
    $|}
    $|
    $|///|
    $|\{vis}impl @reflect.Message for \{name} with fn which_oneof(self, oneof : @reflect.OneofDescriptor) -> Int32? {
    $|  let _ = self
    $|  match oneof.name {
    $|\{oneof_arms.join("\n")}
    $|    _ => None
    $|  }
    $|}
    $|
    $|///|
    $|\{vis}impl @reflect.Message for \{name} with fn get_unknown(_self) -> @reflect.RawFields {
    $|  @reflect.RawFields::from_bytes(b"")
    $|}
    $|
    $|///|
    $|\{vis}impl @reflect.Message for \{name} with fn set_unknown(_self, _raw : @reflect.RawFields) -> Unit {
    $|  ()
    $|}
    $|
    $|///|
    $|\{vis}extend \{name} with @reflect.Message::{descriptor, message_type, is_valid, range, range_extensions, has, clear, get, set, mutable, new_field, which_oneof, get_unknown, set_unknown}
    $|
    $|///|
    $|\{vis}impl @reflect.Fresh for \{name} with fn fresh(_self) -> \{name} {
    $|  \{name}::new()
    $|}
    $|
    $|///|
    $|\{vis}extend \{name} with @reflect.Fresh::{fresh}
    $|
    $|///|
    $|/// Encode this message to protobuf wire bytes.
    $|\{vis}fn \{name}::encode_proto(self : \{name}) -> Bytes raise @proto.Refused {
    $|  @proto.encode(self)
    $|}
    $|
    $|///|
    $|/// Decode a message from protobuf wire bytes.
    $|\{vis}fn \{name}::decode_proto(bytes : BytesView) -> \{name} raise @proto.Refused {
    $|  let msg = \{name}::new()
    $|  @proto.decode(bytes, msg)
    $|  msg
    $|}
  )
}
