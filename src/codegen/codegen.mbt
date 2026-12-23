// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Generator translating `#proto.message`, `#proto.field`, `#proto.skip`,
/// `#proto.enum`, and `#proto.value` attributes into `@reflect.Message`,
/// `@reflect.Fresh`, and `@reflect.FileDescriptor` implementations.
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
fn at(attr : @attribute.Attribute, file : String) -> String {
  "\{file}:\{attr.loc.start.lnum}:\{attr.loc.start.column()}"
}

///|
fn proto_attrs(
  attrs : @list.List[@attribute.Attribute],
  file : String,
) -> Array[@attribute.Attribute] raise {
  for attr in attrs {
    if @attr.name_of(attr) is None && attr.raw.has_prefix("#proto.") {
      fail("\{at(attr, file)}: `\{attr.raw}` does not parse as an annotation")
    }
  }
  @attr.under(attrs, "proto")
}

///|
fn single(
  found : Array[@attribute.Attribute],
  names : Array[String],
  what : String,
  file : String,
) -> @attribute.Attribute? raise {
  for attr in found {
    guard @attr.name_of(attr) is Some(n) && names.contains(n) else {
      let n = @attr.name_of(attr).unwrap_or("?")
      fail("\{at(attr, file)}: `#\{n}` does not go on \{what}")
    }
  }
  match found {
    [] => None
    [one] => Some(one)
    [_, second, ..] =>
      fail("\{at(second, file)}: one `#proto.*` per declaration")
  }
}

///|
fn parse_int(text : String, where_ : String) -> Int32 raise {
  @string.parse_int(text.trim(chars=" ")) catch {
    _ => fail("\{where_}: `\{text}` is not an integer")
  }
}

///|
fn validate_field_number(n : Int32, where_ : String) -> Unit raise {
  if n < 1 || n > 0x1FFF_FFFF {
    fail("\{where_}: field number \{n} out of range [1, 536870911]")
  }
  if n >= 19000 && n <= 19999 {
    fail("\{where_}: field number \{n} in reserved range 19000..19999")
  }
}

///|
fn check_pkg(
  current : String?,
  next : String,
  where_ : String,
) -> String? raise {
  match current {
    Some(p) if p != next =>
      fail("\{where_}: package `\{next}` differs from `\{p}` in the same file")
    _ => Some(next)
  }
}

///|
pub impl @gen.Generator for ProtoGenerator with fn generate(self, decls) {
  let _ = self
  let msg_spec = @attr.Spec::new("proto.message")
    .optional("name", @attr.Str)
    .optional("pkg", @attr.Str)
  let enum_spec = @attr.Spec::new("proto.enum")
    .optional("name", @attr.Str)
    .optional("pkg", @attr.Str)
  let field_spec = @attr.Spec::new("proto.field")
    .optional("number", @attr.Str)
    .optional("tag", @attr.Str)
    .optional("name", @attr.Str)
    .optional("wire", @attr.Str)
  let skip_spec = @attr.Spec::new("proto.skip")
  let value_spec = @attr.Spec::new("proto.value")
    .optional("number", @attr.Str)
    .optional("tag", @attr.Str)
    .optional("name", @attr.Str)
  let rpc_svc_spec = @attr.Spec::new("rpc.service").optional("name", @attr.Str)

  let msg_names : Map[String, String] = Map([])
  let enum_names : Map[String, String] = Map([])
  let places : Map[String, String] = Map([])
  let mut pkg : String? = None
  let mut rpc_pkg : String? = None
  let mut source_file = "proto.mbt"

  let claim = (proto : String, where_ : String) => {
    if places.get(proto) is Some(first) {
      fail("\{where_}: `\{proto}` is already declared at \{first}")
    }
    places[proto] = where_
  }

  // Pass 1: collect message/enum names and package name.
  for decl in decls {
    match decl {
      @gen.Decl::Struct(name~, attrs~, file~, ..) => {
        if single(proto_attrs(attrs, file), ["proto.message"], "a struct", file)
          is Some(attr) {
          source_file = file
          let args = msg_spec.bind(attr, file~)
          let proto = args.str("name").unwrap_or(name)
          claim(proto, at(attr, file))
          msg_names[name] = proto
          if args.str("pkg") is Some(p) {
            pkg = check_pkg(pkg, p, at(attr, file))
          }
        }
        // Fallback: reuse package prefix of a co-located `#rpc.service(name="pkg.Svc")`.
        for rattr in @attr.under(attrs, "rpc") {
          if @attr.name_of(rattr) is Some("rpc.service") {
            let rargs = rpc_svc_spec.bind(rattr, file~)
            if rargs.str("name") is Some(full) && parent_of(full) is Some(rp) {
              rpc_pkg = check_pkg(rpc_pkg, rp, at(rattr, file))
            }
          }
        }
      }
      @gen.Decl::Enum(name~, attrs~, file~, ..) =>
        if single(proto_attrs(attrs, file), ["proto.enum"], "an enum", file)
          is Some(attr) {
          source_file = file
          let args = enum_spec.bind(attr, file~)
          let proto = args.str("name").unwrap_or(name)
          claim(proto, at(attr, file))
          enum_names[name] = proto
          if args.str("pkg") is Some(p) {
            pkg = check_pkg(pkg, p, at(attr, file))
          }
        }
      _ => ()
    }
  }

  if msg_names.is_empty() && enum_names.is_empty() {
    return @quote.join([])
  }

  let effective_pkg = match pkg {
    Some(p) => p
    None => rpc_pkg.unwrap_or("")
  }

  for proto, where_ in places {
    if parent_of(proto) is Some(parent) {
      let mut found = false
      for _, mp in msg_names {
        if mp == parent {
          found = true
          break
        }
      }
      if !found {
        fail(
          "\{where_}: `\{proto}` nests in `\{parent}`, which is no `#proto.message` here",
        )
      }
    }
  }

  // Pass 2: build message and enum specs with full validation.
  let all_msgs : Array[MsgSpec] = []
  let all_enums : Array[EnumSpec] = []

  for decl in decls {
    match decl {
      @gen.Decl::Struct(name~, fields~, attrs~, public~, file~, ..) => {
        if !msg_names.contains(name) {
          for f in fields {
            if proto_attrs(f.attrs, file) is [first, ..] {
              fail(
                "\{at(first, file)}: `\{name}` has no `#proto.message`, so its fields take no `#proto.*`",
              )
            }
          }
          continue
        }
        let msg_attr = proto_attrs(attrs, file)[0]
        let where_ = at(msg_attr, file)
        let proto_name = msg_names[name]
        let fspecs : Array[FieldSpec] = []
        let oneofs : Array[String] = []
        let seen : Map[Int32, String] = Map([])
        let mut next = 1
        for f in fields {
          let fattr = single(
            proto_attrs(f.attrs, file),
            ["proto.field", "proto.skip"],
            "a field",
            file,
          )
          let fwhere = match fattr {
            Some(a) => at(a, file)
            None => where_
          }
          if fattr is Some(a) && @attr.name_of(a) is Some("proto.skip") {
            ignore(skip_spec.bind(a, file~))
            fspecs.push({
              name: f.name,
              proto_name: f.name,
              number: 0,
              base: Scalar(Bool),
              card: Single,
              skipped: true,
              oneof_index: None,
            })
            continue
          }
          let fargs = match fattr {
            Some(a) => Some(field_spec.bind(a, file~))
            None => None
          }
          let wire_override = match fargs {
            Some(a) => a.str("wire")
            None => None
          }
          let num_text = match fargs {
            Some(a) =>
              match (a.str("number"), a.str("tag")) {
                (Some(n), Some(t)) if n != t =>
                  fail(
                    "\{fwhere}: field `\{f.name}` sets both number=\{n} and tag=\{t}",
                  )
                (Some(n), _) => Some(n)
                (None, Some(t)) => Some(t)
                (None, None) => None
              }
            None => None
          }
          let number = match num_text {
            Some(t) => parse_int(t, fwhere)
            None => next
          }
          validate_field_number(number, fwhere)
          if seen.get(number) is Some(other) {
            fail(
              "\{fwhere}: field `\{f.name}` takes number \{number}, already `\{other}`'s",
            )
          }
          seen[number] = f.name
          next = number + 1
          guard resolve_field_type(f.ty, wire_override, msg_names, enum_names)
            is Some((base, card, _elem_ty)) else {
            fail("\{fwhere}: field `\{f.name}`: `\{f.ty}` has no protobuf type")
          }
          if !(card is (Repeated | Keyed(_))) && !f.mutable {
            fail(
              "\{fwhere}: field `\{name}.\{f.name}` must be declared `mut` for `@reflect.Message` decoding",
            )
          }
          let p_name = match fargs {
            Some(a) => a.str("name").unwrap_or(f.name)
            None => f.name
          }
          let oneof_index = if card is Optional {
            let idx = oneofs.length()
            oneofs.push("_" + p_name)
            Some(idx)
          } else {
            None
          }
          fspecs.push({
            name: f.name,
            proto_name: p_name,
            number,
            base,
            card,
            skipped: false,
            oneof_index,
          })
        }
        all_msgs.push({
          struct_name: name,
          proto_name,
          public,
          fields: fspecs,
          oneofs,
        })
      }
      @gen.Decl::Enum(name~, public~, file~, raw~, ..) => {
        if !enum_names.contains(name) {
          if raw is TopTypeDef({ components: Variant(constrs), .. }) {
            for c in constrs {
              if proto_attrs(c.attrs, file) is [first, ..] {
                fail(
                  "\{at(first, file)}: `\{name}` has no `#proto.enum`, so its constructors take no `#proto.*`",
                )
              }
            }
          }
          continue
        }
        guard raw is TopTypeDef({ components: Variant(constrs), .. }) else {
          fail("\{file}: `#proto.enum` goes on an enum")
        }
        let proto_name = enum_names[name]
        let values : Array[EnumValSpec] = []
        let mut carrier : String? = None
        let seen : Map[Int32, String] = Map([])
        let mut next = 0
        for c in constrs {
          let ctor = c.name.name
          let cattr = single(
            proto_attrs(c.attrs, file),
            ["proto.value"],
            "a constructor",
            file,
          )
          let cwhere = match cattr {
            Some(a) => at(a, file)
            None => file
          }
          if c.args is Some(params) {
            guard params.to_array()
              is [
                {
                  ty: Name(
                    constr_id={ id: Ident(name="Int" | "Int32"), .. },
                    ..
                  ),
                  ..
                },
              ] &&
              cattr is None &&
              carrier is None else {
              fail(
                "\{cwhere}: `\{name}::\{ctor}` carries a payload; at most one constructor may hold an `Int` for unknown values",
              )
            }
            carrier = Some(ctor)
            continue
          }
          let cargs = match cattr {
            Some(a) => Some(value_spec.bind(a, file~))
            None => None
          }
          let given_text = match cargs {
            Some(a) =>
              match (a.str("number"), a.str("tag")) {
                (Some(n), Some(t)) if n != t =>
                  fail(
                    "\{cwhere}: `\{ctor}` sets both number=\{n} and tag=\{t}",
                  )
                (Some(n), _) => Some(n)
                (None, Some(t)) => Some(t)
                (None, None) => None
              }
            None => None
          }
          let given = match given_text {
            Some(t) => Some(parse_int(t, cwhere))
            None => None
          }
          let tagged = match c.tag {
            Some((t, _)) => Some(parse_int(t, cwhere))
            None => None
          }
          let num = match (tagged, given) {
            (Some(t), Some(g)) if t != g =>
              fail("\{cwhere}: `\{ctor}` is tagged \{t} but numbered \{g}")
            (Some(t), _) => t
            (None, Some(g)) => g
            (None, None) => next
          }
          if values.is_empty() && num != 0 {
            fail(
              "\{cwhere}: a proto3 enum's first value must be 0; `\{ctor}` is \{num}",
            )
          }
          if seen.get(num) is Some(other) {
            fail(
              "\{cwhere}: `\{ctor}` takes number \{num}, already `\{other}`'s",
            )
          }
          seen[num] = ctor
          next = num + 1
          let vname = match cargs {
            Some(a) =>
              a
              .str("name")
              .unwrap_or(
                upper_snake(simple_of(proto_name)) + "_" + upper_snake(ctor),
              )
            None => upper_snake(simple_of(proto_name)) + "_" + upper_snake(ctor)
          }
          values.push({ ctor, proto_name: vname, number: num, })
        }
        if values.is_empty() {
          fail("\{file}: enum `\{name}` has no value")
        }
        all_enums.push({ enum_name: name, proto_name, public, values, carrier, })
      }
      _ => ()
    }
  }

  let stem = source_file
    .exact_view(
      end=if source_file.has_suffix(".mbt") {
        source_file.length() - 4
      } else {
        source_file.length()
      },
    )
    .to_owned()
  let stem = match stem.rev_find("/") {
    Some(i) => stem.exact_view(start=i + 1).to_owned()
    None => stem
  }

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

  let parts : Array[String] = []
  parts.push(
    (
      $|///|
      $|pub fn proto_file_descriptor_proto() -> @desc.FileDescriptorProto {
      $|  @desc.FileDescriptorProto::{
      $|    name: \{quoted(stem + ".proto")},
      $|    package_name: \{quoted(effective_pkg)},
      $|    syntax: "proto3",
      $|    message_type: [\{top_msgs.join(", ")}],
      $|    enum_type: [\{top_enums.join(", ")}],
      $|    service: [],
      $|    extension: [],
      $|    dependency: [],
      $|    public_dependency: [],
      $|    edition: None,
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
