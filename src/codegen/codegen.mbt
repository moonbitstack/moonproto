// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Generator translating `#proto.message`, `#proto.field`, `#proto.skip`,
/// `#proto.enum`, and `#proto.value` attributes into `@reflect.Message`,
/// `@reflect.Fresh`, and `@reflect.FileDescriptor` implementations.
/// Supports `#proto.field(zero_copy=true)` and `#proto.message(edition="2024")`.
pub(all) struct ProtoGenerator {}

///|
/// Construct a `ProtoGenerator`.
pub fn ProtoGenerator::new() -> ProtoGenerator {
  ProtoGenerator::{ }
}

///|
pub impl @gen.Generator for ProtoGenerator with fn name(_) {
  "moonproto"
}

///|
pub impl @gen.Generator for ProtoGenerator with fn generate(self, decls) {
  let _ = self
  let msg_spec = @attr.Spec::new("proto.message")
    .optional("name", @attr.Str)
    .optional("pkg", @attr.Str)
    .optional("edition", @attr.Str)
  let enum_spec = @attr.Spec::new("proto.enum")
    .optional("name", @attr.Str)
    .optional("pkg", @attr.Str)
  let field_spec = @attr.Spec::new("proto.field")
    .optional("number", @attr.Str)
    .optional("tag", @attr.Str)
    .optional("name", @attr.Str)
    .optional("wire", @attr.Str)
    .optional("zero_copy", @attr.Str)
  let skip_spec = @attr.Spec::new("proto.skip")
  let value_spec = @attr.Spec::new("proto.value")
    .optional("number", @attr.Str)
    .optional("tag", @attr.Str)
    .optional("name", @attr.Str)
  let rpc_svc_spec = @attr.Spec::new("rpc.service").optional("name", @attr.Str)

  let (msg_names, enum_names, places, pkg, rpc_pkg, source_file, edition) = collect_decls(
    decls, msg_spec, enum_spec, rpc_svc_spec,
  )

  if msg_names.is_empty() && enum_names.is_empty() {
    return @quote.join([])
  }

  let effective_pkg = match pkg {
    Some(p) => p
    None => rpc_pkg.unwrap_or("")
  }
  validate_nesting(places, msg_names)

  let (all_msgs, all_enums) = build_specs(
    decls, msg_names, enum_names, field_spec, skip_spec, value_spec,
  )

  let stem = file_stem(source_file)
  let top_msgs : Array[String] = []
  for m in all_msgs {
    if parent_of(m.proto_name) is None {
      top_msgs.push(
        emit_message_proto_expr(
          m, effective_pkg, all_msgs, all_enums, msg_names, enum_names,
        ),
      )
    }
  }
  let top_enums : Array[String] = []
  for e in all_enums {
    if parent_of(e.proto_name) is None {
      top_enums.push(emit_enum_proto_expr(e))
    }
  }

  let (syntax_lit, edition_expr) = match edition {
    Some(ed) => ("\"editions\"", "Some(" + quoted(ed) + ")")
    None => ("\"proto3\"", "None")
  }

  let parts : Array[String] = []
  parts.push(
    (
      $|///|
      $|pub fn proto_file_descriptor_proto() -> @desc.FileDescriptorProto {
      $|  @desc.FileDescriptorProto::{
      $|    name: \{quoted(stem + ".proto")},
      $|    package_name: \{quoted(effective_pkg)},
      $|    syntax: \{syntax_lit},
      $|    message_type: [\{top_msgs.join(", ")}],
      $|    enum_type: [\{top_enums.join(", ")}],
      $|    service: [],
      $|    extension: [],
      $|    dependency: [],
      $|    public_dependency: [],
      $|    edition: \{edition_expr},
      $|    features: @desc.features_auto,
      $|    options: [],
      $|  }
      $|}
      $|
      $|///|
      $|let proto_cached_file : @reflect.FileDescriptor = @desc.build_file(proto_file_descriptor_proto()) catch {
      $|  _ => abort("moonproto: descriptor could not be built")
      $|}
      $|
      $|///|
      $|pub fn proto_file_descriptor() -> @reflect.FileDescriptor {
      $|  proto_cached_file
      $|}
      $|
      $|///|
      $|fn proto_find_in(items : Array[@reflect.MessageDescriptor], name : String) -> @reflect.MessageDescriptor? {
      $|  for item in items {
      $|    if item.full_name == name {
      $|      return Some(item)
      $|    }
      $|    match proto_find_in(item.nested_messages, name) {
      $|      Some(found) => return Some(found)
      $|      None => ()
      $|    }
      $|  }
      $|  None
      $|}
      $|
      $|///|
      $|fn proto_find_message(name : String) -> @reflect.MessageDescriptor {
      $|  match proto_find_in(proto_cached_file.messages, name) {
      $|    Some(found) => found
      $|    None => abort("moonproto: missing " + name)
      $|  }
      $|}
    ),
  )

  for e in all_enums {
    parts.push(emit_enum_impl(e))
  }
  for m in all_msgs {
    parts.push(emit_message_impl(m, effective_pkg))
  }

  @quote.items(parts.join("\n\n")).render()
}
