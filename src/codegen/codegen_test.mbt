// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "compile-time #proto.message and #proto.enum codegen" {
  let src =
    #|#proto.enum
    #|pub enum Role {
    #|  #proto.value(number="0")
    #|  Guest
    #|  #proto.value(number="2")
    #|  Admin
    #|}
    #|
    #|#proto.message(pkg="demo")
    #|pub struct User {
    #|  #proto.field(number="1")
    #|  mut id : Int64
    #|  #proto.field(number="2")
    #|  mut name : String
    #|  #proto.field(number="3", wire="sint32")
    #|  mut score : Int32
    #|  #proto.field(number="4")
    #|  mut nickname : String?
    #|  #proto.field(number="5")
    #|  mut role : Role
    #|  tags : Array[String]
    #|  extras : Map[String, Int64]
    #|  #proto.skip
    #|  cached : Bool
    #|}
  let code = @gen.render(@codegen.ProtoGenerator::new(), [("user.mbt", src)])
  assert_true(code.contains("pub fn proto_file_descriptor_proto("))
  assert_true(code.contains("pub fn proto_file_descriptor("))
  assert_true(code.contains("pub fn Role::code("))
  assert_true(code.contains("pub fn Role::of("))
  assert_true(code.contains("pub impl @reflect.Message for User"))
  assert_true(code.contains("pub impl @reflect.Fresh for User"))
  assert_true(code.contains("pub fn User::encode_proto("))
  assert_true(code.contains("pub fn User::decode_proto("))
  assert_true(code.contains("proto3_optional: true"))
  assert_true(code.contains("map_entry: true"))
}

///|
test "legacy tag= alias and rpc.service package fallback work" {
  let src =
    #|#proto.message
    #|pub struct Ping {
    #|  #proto.field(tag="1")
    #|  mut text : String
    #|}
    #|
    #|#rpc.service(name="echo.Echo")
    #|pub struct Echo {}
  let code = @gen.render(@codegen.ProtoGenerator::new(), [("echo.mbt", src)])
  assert_true(code.contains("package_name: \"echo\""))
  assert_true(code.contains("echo.Ping"))
}

///|
test "non-mut scalar, duplicate, reserved, or nonzero-first enum refused" {
  let non_mut =
    #|#proto.message
    #|pub struct Bad {
    #|  #proto.field(number="1")
    #|  a : Int32
    #|}
  let r0 : Result[String, Error] = Ok(
    @gen.render(@codegen.ProtoGenerator::new(), [("bad.mbt", non_mut)]),
  ) catch {
    e => Err(e)
  }
  assert_true(r0 is Err(_))

  let dup =
    #|#proto.message
    #|pub struct Dup {
    #|  #proto.field(number="1")
    #|  mut a : Int32
    #|  #proto.field(number="1")
    #|  mut b : Int32
    #|}
  let r1 : Result[String, Error] = Ok(
    @gen.render(@codegen.ProtoGenerator::new(), [("dup.mbt", dup)]),
  ) catch {
    e => Err(e)
  }
  assert_true(r1 is Err(_))

  let reserved =
    #|#proto.message
    #|pub struct Reserved {
    #|  #proto.field(number="19000")
    #|  mut a : Int32
    #|}
  let r2 : Result[String, Error] = Ok(
    @gen.render(@codegen.ProtoGenerator::new(), [("res.mbt", reserved)]),
  ) catch {
    e => Err(e)
  }
  assert_true(r2 is Err(_))

  let bad_enum =
    #|#proto.enum
    #|pub enum BadEnum {
    #|  One = 1
    #|}
  let r3 : Result[String, Error] = Ok(
    @gen.render(@codegen.ProtoGenerator::new(), [("e.mbt", bad_enum)]),
  ) catch {
    e => Err(e)
  }
  assert_true(r3 is Err(_))

  let bad_nest =
    #|#proto.message(name="Outer.Inner")
    #|pub struct Inner {
    #|  mut x : Int32
    #|}
  let r4 : Result[String, Error] = Ok(
    @gen.render(@codegen.ProtoGenerator::new(), [("n.mbt", bad_nest)]),
  ) catch {
    e => Err(e)
  }
  assert_true(r4 is Err(_))
}
