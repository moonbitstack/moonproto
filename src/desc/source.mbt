// Render a runtime `@reflect.FileDescriptor` back into canonical `.proto` source.

///|
fn proto_scalar_keyword(kind : @reflect.Kind) -> String? {
  match kind {
    Double => Some("double")
    Float => Some("float")
    Int64 => Some("int64")
    Uint64 => Some("uint64")
    Int32 => Some("int32")
    Fixed64 => Some("fixed64")
    Fixed32 => Some("fixed32")
    Bool => Some("bool")
    String => Some("string")
    Bytes => Some("bytes")
    Uint32 => Some("uint32")
    Sfixed32 => Some("sfixed32")
    Sfixed64 => Some("sfixed64")
    Sint32 => Some("sint32")
    Sint64 => Some("sint64")
    Message | Group | Enum => None
  }
}

///|
fn field_type_text(field : @reflect.FieldDescriptor) -> String {
  match proto_scalar_keyword(field.kind) {
    Some(kw) => kw
    None =>
      match field.kind {
        @reflect.Enum =>
          match field.enum_type {
            Some(name) => dotted(name)
            None => ""
          }
        _ =>
          match field.message_type {
            Some(name) => dotted(name)
            None => ""
          }
      }
  }
}

///|
fn write_enum_source(
  out : StringBuilder,
  item : @reflect.EnumDescriptor,
  indent : String,
) -> Unit {
  out.write_string("\{indent}enum \{item.name} {\n")
  for v in item.values {
    out.write_string("\{indent}  \{v.name} = \{v.number};\n")
  }
  out.write_string("\{indent}}\n")
}

///|
fn write_message_source(
  out : StringBuilder,
  m : @reflect.MessageDescriptor,
  indent : String,
  proto3 : Bool,
) -> Unit {
  out.write_string("\{indent}message \{m.name} {\n")
  let inner = indent + "  "
  let written : Array[Int32] = []
  for f in m.fields {
    if f.is_map {
      match (f.map_key_field, f.map_value_field) {
        (Some(k), Some(v)) =>
          out.write_string(
            "\{inner}map<\{field_type_text(k)}, \{field_type_text(v)}> \{f.name} = \{f.number};\n",
          )
        _ => ()
      }
      continue
    }
    let synthetic = match f.oneof_index {
      Some(idx) =>
        idx >= 0 && idx < m.oneofs.length() && m.oneofs[idx].synthetic
      None => false
    }
    match f.oneof_index {
      Some(idx) if !synthetic => {
        if written.contains(idx) {
          continue
        }
        written.push(idx)
        let name = if idx >= 0 && idx < m.oneofs.length() {
          m.oneofs[idx].name
        } else {
          "oneof_\{idx}"
        }
        out.write_string("\{inner}oneof \{name} {\n")
        for g in m.fields {
          if g.oneof_index == Some(idx) {
            out.write_string(
              "\{inner}  \{field_type_text(g)} \{g.name} = \{g.number};\n",
            )
          }
        }
        out.write_string("\{inner}}\n")
      }
      _ => {
        let label = match f.cardinality {
          @reflect.Repeated => "repeated "
          @reflect.Required => "required "
          @reflect.Optional =>
            if synthetic || (!proto3 && f.has_presence) {
              "optional "
            } else {
              ""
            }
        }
        out.write_string(
          "\{inner}\{label}\{field_type_text(f)} \{f.name} = \{f.number};\n",
        )
      }
    }
  }
  for nested in m.nested_messages {
    if !nested.is_map_entry {
      write_message_source(out, nested, inner, proto3)
    }
  }
  for item in m.nested_enums {
    write_enum_source(out, item, inner)
  }
  out.write_string("\{indent}}\n")
}

///|
/// Format a runtime `@reflect.FileDescriptor` as canonical `.proto` source.
/// Qualified type names are written with leading dots, maps as `map<K, V>`,
/// and proto3 `optional` fields without their synthetic oneofs.
pub fn file_source(file : @reflect.FileDescriptor) -> String {
  let out = StringBuilder()
  let proto3 = file.syntax == @reflect.Proto3
  let syntax_text = match file.syntax {
    @reflect.Proto2 => "proto2"
    @reflect.Proto3 => "proto3"
    @reflect.Editions => "editions"
  }
  out.write_string("syntax = \"\{syntax_text}\";\n")
  if file.package_name.length() > 0 {
    out.write_string("\npackage \{file.package_name};\n")
  }
  if !file.dependencies.is_empty() {
    out.write_string("\n")
    for dep in file.dependencies {
      out.write_string("import \"\{dep}\";\n")
    }
  }
  for m in file.messages {
    out.write_string("\n")
    write_message_source(out, m, "", proto3)
  }
  for item in file.enums {
    out.write_string("\n")
    write_enum_source(out, item, "")
  }
  for svc in file.services {
    out.write_string("\nservice \{svc.name} {\n")
    for m in svc.methods {
      let input = (if m.streaming_client { "stream " } else { "" }) +
        dotted(m.input_type)
      let output = (if m.streaming_server { "stream " } else { "" }) +
        dotted(m.output_type)
      out.write_string("  rpc \{m.name}(\{input}) returns (\{output});\n")
    }
    out.write_string("}\n")
  }
  out.to_string()
}
