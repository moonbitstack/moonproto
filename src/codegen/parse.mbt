// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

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
fn file_stem(source_file : String) -> String {
  let stem = source_file
    .exact_view(
      end=if source_file.has_suffix(".mbt") {
        source_file.length() - 4
      } else {
        source_file.length()
      },
    )
    .to_owned()
  match stem.rev_find("/") {
    Some(i) => stem.exact_view(start=i + 1).to_owned()
    None => stem
  }
}

///|
fn validate_nesting(
  places : Map[String, String],
  msg_names : Map[String, String],
) -> Unit raise {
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
}

///|
fn collect_decls(
  decls : Array[@gen.Decl],
  msg_spec : @attr.Spec,
  enum_spec : @attr.Spec,
  rpc_svc_spec : @attr.Spec,
) -> (
  Map[String, String],
  Map[String, String],
  Map[String, String],
  String?,
  String?,
  String,
  String?,
) raise {
  let msg_names : Map[String, String] = Map([])
  let enum_names : Map[String, String] = Map([])
  let places : Map[String, String] = Map([])
  let mut pkg : String? = None
  let mut rpc_pkg : String? = None
  let mut source_file = "proto.mbt"
  let mut edition : String? = None

  let claim = (proto : String, where_ : String) => {
    if places.get(proto) is Some(first) {
      fail("\{where_}: `\{proto}` is already declared at \{first}")
    }
    places[proto] = where_
  }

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
          if args.str("edition") is Some(ed) {
            if ed != "2023" && ed != "2024" {
              fail("\{at(attr, file)}: unsupported edition `\{ed}`")
            }
            edition = Some(ed)
          }
        }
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
  (msg_names, enum_names, places, pkg, rpc_pkg, source_file, edition)
}

///|
fn build_specs(
  decls : Array[@gen.Decl],
  msg_names : Map[String, String],
  enum_names : Map[String, String],
  field_spec : @attr.Spec,
  skip_spec : @attr.Spec,
  value_spec : @attr.Spec,
) -> (Array[MsgSpec], Array[EnumSpec]) raise {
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
          // Validate optional zero_copy flag when specified.
          if fargs is Some(a) && a.str("zero_copy") is Some(zc) {
            if zc != "true" && zc != "false" {
              fail("\{fwhere}: zero_copy must be \"true\" or \"false\"")
            }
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
        all_enums.push(
          build_enum_spec(name, public, file, raw, enum_names, value_spec),
        )
      }
      _ => ()
    }
  }
  (all_msgs, all_enums)
}
