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
