// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Generator translating `#proto.message` / `#proto.field` and
/// `#proto.enum` / `#proto.value` attributes into typed `@wire` codecs.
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
fn parse_tag_int(s : String) -> Int32 raise {
  let trimmed = s.trim()
  if trimmed.is_empty() {
    fail("Refused: empty protobuf tag")
  }
  let mut sign = 1
  let mut idx = 0
  if trimmed[0].to_int().unsafe_to_char() == '-' {
    sign = -1
    idx = 1
  }
  let mut acc = 0
  while idx < trimmed.length() {
    let c = trimmed[idx].to_int().unsafe_to_char()
    if c < '0' || c > '9' {
      fail("Refused: non-integer protobuf tag '" + s + "'")
    }
    acc = acc * 10 + (c.to_int() - '0'.to_int())
    idx += 1
  }
  acc * sign
}

///|
fn validate_field_tag(tag : Int32) -> Unit raise {
  if tag < 1 || tag > 0x1FFF_FFFF {
    fail(
      "Refused: protobuf field tag out of range [1, 536870911]: " +
      tag.to_string(),
    )
  }
  if tag >= 19000 && tag <= 19999 {
    fail(
      "Refused: protobuf field tag in reserved range 19000..19999: " +
      tag.to_string(),
    )
  }
}

///|
fn wire_type_for(ty : String, wire_override : String?) -> String raise {
  match wire_override {
    Some(w) =>
      match w {
        "varint" | "sint32" | "sint64" | "fixed32" | "fixed64" | "bytes" => w
        _ => fail("Refused: unknown protobuf wire override '" + w + "'")
      }
    None =>
      match ty {
        "Int" | "Int32" | "Int64" | "UInt" | "UInt32" | "UInt64" | "Bool" =>
          "varint"
        "Float" => "fixed32"
        "Double" => "fixed64"
        "String" | "Bytes" => "bytes"
        _ => fail("Refused: unsupported #proto.message field type '" + ty + "'")
      }
  }
}

///|
fn default_val_for(ty : String) -> @quote.Code raise {
  match ty {
    "Int" | "Int32" => @quote.expr("0").render()
    "Int64" => @quote.expr("0L").render()
    "UInt" | "UInt32" => @quote.expr("0U").render()
    "UInt64" => @quote.expr("0UL").render()
    "Bool" => @quote.expr("false").render()
    "Float" => @quote.expr("(0.0 : Float)").render()
    "Double" => @quote.expr("0.0").render()
    "String" => @quote.expr("\"\"").render()
    "Bytes" => @quote.expr("b\"\"").render()
    _ => fail("Refused: unsupported field type '" + ty + "'")
  }
}

///|
fn render_encode_stmt(
  fname : String,
  ty : String,
  tag : Int32,
  wire : String,
) -> @quote.Code raise {
  let f = @quote.ident(fname)
  let t = @quote.int(tag)
  match wire {
    "varint" =>
      match ty {
        "Bool" =>
          @quote.expr(
            "if self.$f { @wire.append_tag(buf, $t, @wire.WireType::Varint); @wire.append_varint(buf, @wire.encode_bool(self.$f)) }",
          )
          .set("f", f)
          .set("t", t)
          .render()
        "Int" | "Int32" =>
          @quote.expr(
            "if self.$f != 0 { @wire.append_tag(buf, $t, @wire.WireType::Varint); @wire.append_varint(buf, self.$f.to_int64().reinterpret_as_uint64()) }",
          )
          .set("f", f)
          .set("t", t)
          .render()
        "Int64" =>
          @quote.expr(
            "if self.$f != 0L { @wire.append_tag(buf, $t, @wire.WireType::Varint); @wire.append_varint(buf, self.$f.reinterpret_as_uint64()) }",
          )
          .set("f", f)
          .set("t", t)
          .render()
        "UInt" | "UInt32" =>
          @quote.expr(
            "if self.$f != 0U { @wire.append_tag(buf, $t, @wire.WireType::Varint); @wire.append_varint(buf, self.$f.to_uint64()) }",
          )
          .set("f", f)
          .set("t", t)
          .render()
        _ =>
          @quote.expr(
            "if self.$f != 0UL { @wire.append_tag(buf, $t, @wire.WireType::Varint); @wire.append_varint(buf, self.$f) }",
          )
          .set("f", f)
          .set("t", t)
          .render()
      }
    "sint32" =>
      @quote.expr(
        "if self.$f != 0 { @wire.append_tag(buf, $t, @wire.WireType::Varint); @wire.append_varint(buf, @wire.encode_zigzag(self.$f.to_int64())) }",
      )
      .set("f", f)
      .set("t", t)
      .render()
    "sint64" =>
      @quote.expr(
        "if self.$f != 0L { @wire.append_tag(buf, $t, @wire.WireType::Varint); @wire.append_varint(buf, @wire.encode_zigzag(self.$f)) }",
      )
      .set("f", f)
      .set("t", t)
      .render()
    "fixed32" =>
      if ty == "Float" {
        @quote.expr(
          "if self.$f != (0.0 : Float) { @wire.append_tag(buf, $t, @wire.WireType::Fixed32); @wire.append_fixed32(buf, self.$f.reinterpret_as_uint()) }",
        )
        .set("f", f)
        .set("t", t)
        .render()
      } else {
        @quote.expr(
          "if self.$f != 0U { @wire.append_tag(buf, $t, @wire.WireType::Fixed32); @wire.append_fixed32(buf, self.$f) }",
        )
        .set("f", f)
        .set("t", t)
        .render()
      }
    "fixed64" =>
      if ty == "Double" {
        @quote.expr(
          "if self.$f != 0.0 { @wire.append_tag(buf, $t, @wire.WireType::Fixed64); @wire.append_fixed64(buf, self.$f.reinterpret_as_uint64()) }",
        )
        .set("f", f)
        .set("t", t)
        .render()
      } else {
        @quote.expr(
          "if self.$f != 0UL { @wire.append_tag(buf, $t, @wire.WireType::Fixed64); @wire.append_fixed64(buf, self.$f) }",
        )
        .set("f", f)
        .set("t", t)
        .render()
      }
    _ =>
      if ty == "String" {
        @quote.expr(
          "if !self.$f.is_empty() { @wire.append_tag(buf, $t, @wire.WireType::LengthDelimited); @wire.append_string(buf, self.$f) }",
        )
        .set("f", f)
        .set("t", t)
        .render()
      } else {
        @quote.expr(
          "if self.$f.length() > 0 { @wire.append_tag(buf, $t, @wire.WireType::LengthDelimited); @wire.append_bytes(buf, self.$f[:]) }",
        )
        .set("f", f)
        .set("t", t)
        .render()
      }
  }
}

///|
fn render_decode_branch(
  fname : String,
  ty : String,
  tag : Int32,
  wire : String,
) -> @quote.Code raise {
  let f = @quote.ident(fname)
  let t = @quote.int(tag)
  let tmpl = match wire {
    "varint" =>
      match ty {
        "Bool" =>
          "$t => { if wtype != @wire.WireType::Varint { raise @wire.Refused::WireType(pos, wtype.code()) }; let (v, next) = @wire.consume_varint(bytes, at=pos); $f = @wire.decode_bool(v); pos = next }"
        "Int" | "Int32" =>
          "$t => { if wtype != @wire.WireType::Varint { raise @wire.Refused::WireType(pos, wtype.code()) }; let (v, next) = @wire.consume_varint(bytes, at=pos); $f = v.to_int(); pos = next }"
        "Int64" =>
          "$t => { if wtype != @wire.WireType::Varint { raise @wire.WireType(pos, wtype.code()) }; let (v, next) = @wire.consume_varint(bytes, at=pos); $f = v.reinterpret_as_int64(); pos = next }"
        "UInt" | "UInt32" =>
          "$t => { if wtype != @wire.WireType::Varint { raise @wire.Refused::WireType(pos, wtype.code()) }; let (v, next) = @wire.consume_varint(bytes, at=pos); $f = v.to_uint(); pos = next }"
        _ =>
          "$t => { if wtype != @wire.WireType::Varint { raise @wire.Refused::WireType(pos, wtype.code()) }; let (v, next) = @wire.consume_varint(bytes, at=pos); $f = v; pos = next }"
      }
    "sint32" =>
      "$t => { if wtype != @wire.WireType::Varint { raise @wire.Refused::WireType(pos, wtype.code()) }; let (v, next) = @wire.consume_varint(bytes, at=pos); $f = @wire.decode_zigzag(v).to_int(); pos = next }"
    "sint64" =>
      "$t => { if wtype != @wire.WireType::Varint { raise @wire.Refused::WireType(pos, wtype.code()) }; let (v, next) = @wire.consume_varint(bytes, at=pos); $f = @wire.decode_zigzag(v); pos = next }"
    "fixed32" =>
      if ty == "Float" {
        "$t => { if wtype != @wire.WireType::Fixed32 { raise @wire.Refused::WireType(pos, wtype.code()) }; let (v, next) = @wire.consume_fixed32(bytes, at=pos); $f = Float::reinterpret_from_uint(v); pos = next }"
      } else {
        "$t => { if wtype != @wire.WireType::Fixed32 { raise @wire.Refused::WireType(pos, wtype.code()) }; let (v, next) = @wire.consume_fixed32(bytes, at=pos); $f = v; pos = next }"
      }
    "fixed64" =>
      if ty == "Double" {
        "$t => { if wtype != @wire.WireType::Fixed64 { raise @wire.Refused::WireType(pos, wtype.code()) }; let (v, next) = @wire.consume_fixed64(bytes, at=pos); $f = v.reinterpret_as_double(); pos = next }"
      } else {
        "$t => { if wtype != @wire.WireType::Fixed64 { raise @wire.Refused::WireType(pos, wtype.code()) }; let (v, next) = @wire.consume_fixed64(bytes, at=pos); $f = v; pos = next }"
      }
    _ =>
      if ty == "String" {
        "$t => { if wtype != @wire.WireType::LengthDelimited { raise @wire.Refused::WireType(pos, wtype.code()) }; let (v, next) = @wire.consume_string(bytes, at=pos); $f = v; pos = next }"
      } else {
        "$t => { if wtype != @wire.WireType::LengthDelimited { raise @wire.Refused::WireType(pos, wtype.code()) }; let (v, next) = @wire.consume_bytes(bytes, at=pos); $f = v.to_bytes(); pos = next }"
      }
  }
  @quote.cases(tmpl).set("t", t).set("f", f).render()
}

///|
pub impl @gen.Generator for ProtoGenerator with fn generate(self, decls) {
  let _ = self
  let msg_schema = @attr.Spec::new("proto.message")
  let field_schema = @attr.Spec::new("proto.field")
    .optional("tag", @attr.Str)
    .optional("wire", @attr.Str)
  let enum_schema = @attr.Spec::new("proto.enum")
  let val_schema = @attr.Spec::new("proto.value").optional("tag", @attr.Str)
  let out : Array[@quote.Code] = []

  for decl in decls {
    match decl {
      @gen.Decl::Struct(name~, fields~, attrs~, file~, ..) => {
        let msg_attr = match @attr.find(attrs, "proto.message") {
          Some(a) => a
          None => continue
        }
        let _ = msg_schema.bind(msg_attr, file~)
        let seen_tags : Map[Int32, Bool] = Map([])
        let mut next_tag = 1
        let enc_stmts : Array[@quote.Code] = []
        let init_stmts : Array[@quote.Code] = []
        let dec_cases : Array[@quote.Code] = []
        let ret_fields : Array[@quote.Code] = []

        for f in fields {
          let ty = f.ty.trim().to_owned()
          let mut wire_override : String? = None
          let tag = match @attr.find(f.attrs, "proto.field") {
            Some(fa) => {
              let fargs = field_schema.bind(fa, file~)
              wire_override = fargs.str("wire")
              match fargs.str("tag") {
                Some(ts) => parse_tag_int(ts)
                None => next_tag
              }
            }
            None => next_tag
          }
          validate_field_tag(tag)
          if seen_tags.contains(tag) {
            fail("Refused: duplicate protobuf field tag " + tag.to_string())
          }
          seen_tags[tag] = true
          next_tag = tag + 1
          let wire = wire_type_for(ty, wire_override)
          let fname = f.name
          let fid = @quote.ident(fname)
          enc_stmts.push(render_encode_stmt(fname, ty, tag, wire))
          let init_stmt = @quote.expr("let mut $f = $def")
            .set("f", fid)
            .set("def", default_val_for(ty))
            .render()
          init_stmts.push(init_stmt)
          dec_cases.push(render_decode_branch(fname, ty, tag, wire))
          ret_fields.push(@quote.fields("$f").set("f", fid).render())
        }

        let unknown_case = @quote.cases(
          "_ => { pos = @wire.skip_value(bytes, field_num, wtype, pos, bytes.length(), 0, @wire.limits) }",
        ).render()
        dec_cases.push(unknown_case)

        let tmpl =
          #|///|
          #|/// Encode struct into protobuf wire bytes.
          #|pub fn $T::encode_proto(self : $T) -> Bytes {
          #|  let buf = Buffer()
          #|  $encs*
          #|  buf.to_bytes()
          #|}
          #|
          #|///|
          #|/// Decode struct from protobuf wire bytes.
          #|pub fn $T::decode_proto(bytes : BytesView) -> $T raise @wire.Refused {
          #|  $inits*
          #|  let mut pos = 0
          #|  let end = bytes.length()
          #|  while pos < end {
          #|    let (field_num, wtype, next_pos) = @wire.consume_tag(bytes, at=pos, limit=end)
          #|    pos = next_pos
          #|    match field_num {
          #|      $cases* => ()
          #|    }
          #|  }
          #|  $T::{ $rets* }
          #|}
        let code = @quote.items(tmpl)
          .set("T", @quote.ident(name))
          .splice("encs", enc_stmts)
          .splice("inits", init_stmts)
          .splice("cases", dec_cases)
          .splice("rets", ret_fields)
          .render()
        out.push(code)
      }
      @gen.Decl::Enum(name~, cases~, attrs~, file~, ..) => {
        let enum_attr = match @attr.find(attrs, "proto.enum") {
          Some(a) => a
          None => continue
        }
        let _ = enum_schema.bind(enum_attr, file~)
        let seen_tags : Map[Int32, Bool] = Map([])
        let mut next_tag = 0
        let to_cases : Array[@quote.Code] = []
        let from_cases : Array[@quote.Code] = []
        for c in cases {
          let tag = match @attr.find(c.attrs, "proto.value") {
            Some(va) => {
              let vargs = val_schema.bind(va, file~)
              match vargs.str("tag") {
                Some(ts) => parse_tag_int(ts)
                None => next_tag
              }
            }
            None => next_tag
          }
          if seen_tags.contains(tag) {
            fail("Refused: duplicate protobuf enum tag " + tag.to_string())
          }
          seen_tags[tag] = true
          next_tag = tag + 1
          let cid = @quote.ident(c.name)
          let tid = @quote.int(tag)
          to_cases.push(
            @quote.cases("$C => $t").set("C", cid).set("t", tid).render(),
          )
          from_cases.push(
            @quote.cases("$t => Some($C)").set("t", tid).set("C", cid).render(),
          )
        }
        from_cases.push(@quote.cases("_ => None").render())
        let tmpl =
          #|///|
          #|/// Convert enum variant to its protobuf integer number.
          #|pub fn $T::to_proto_int(self : $T) -> Int32 {
          #|  match self {
          #|    $to_cases* => ()
          #|  }
          #|}
          #|
          #|///|
          #|/// Convert a protobuf integer number to enum variant.
          #|pub fn $T::from_proto_int(v : Int32) -> $T? {
          #|  match v {
          #|    $from_cases* => ()
          #|  }
          #|}
        let code = @quote.items(tmpl)
          .set("T", @quote.ident(name))
          .splice("to_cases", to_cases)
          .splice("from_cases", from_cases)
          .render()
        out.push(code)
      }
      _ => ()
    }
  }
  @quote.join(out)
}
