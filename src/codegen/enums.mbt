///|
fn build_enum_spec(
  name : String,
  public : Bool,
  file : String,
  raw : @syntax.Impl,
  enum_names : Map[String, String],
  value_spec : @attr.Spec,
) -> EnumSpec raise {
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
            ty: Name(constr_id={ id: Ident(name="Int" | "Int32"), .. }, ..),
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
            fail("\{cwhere}: `\{ctor}` sets both number=\{n} and tag=\{t}")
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
      fail("\{cwhere}: `\{ctor}` takes number \{num}, already `\{other}`'s")
    }
    seen[num] = ctor
    next = num + 1
    let vname = match cargs {
      Some(a) =>
        a
        .str("name")
        .unwrap_or(upper_snake(simple_of(proto_name)) + "_" + upper_snake(ctor))
      None => upper_snake(simple_of(proto_name)) + "_" + upper_snake(ctor)
    }
    values.push({ ctor, proto_name: vname, number: num, })
  }
  if values.is_empty() {
    fail("\{file}: enum `\{name}` has no value")
  }
  { enum_name: name, proto_name, public, values, carrier, }
}
