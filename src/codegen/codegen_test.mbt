// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "compile-time #proto.message and #proto.enum codegen" {
  let src =
    #|#proto.enum
    #|pub enum Role {
    #|  #proto.value(tag="0")
    #|  Guest
    #|  #proto.value(tag="2")
    #|  Admin
    #|}
    #|
    #|#proto.message
    #|pub struct User {
    #|  #proto.field(tag="1")
    #|  id : Int64
    #|  #proto.field(tag="2")
    #|  name : String
    #|  #proto.field(tag="3", wire="sint32")
    #|  score : Int32
    #|}
  let code = @gen.render(@codegen.ProtoGenerator::new(), [("user.mbt", src)])
  assert_true(code.contains("pub fn Role::to_proto_int("))
  assert_true(code.contains("pub fn Role::from_proto_int("))
  assert_true(code.contains("pub fn User::encode_proto("))
  assert_true(code.contains("pub fn User::decode_proto("))
  assert_true(code.contains("@wire.encode_zigzag"))
  assert_true(code.contains("@wire.decode_zigzag"))
}

///|
test "duplicate or reserved protobuf tags are refused at codegen time" {
  let dup =
    #|#proto.message
    #|pub struct Dup {
    #|  #proto.field(tag="1")
    #|  a : Int32
    #|  #proto.field(tag="1")
    #|  b : Int32
    #|}
  let res1 : Result[String, Error] = Ok(
    @gen.render(@codegen.ProtoGenerator::new(), [("dup.mbt", dup)]),
  ) catch {
    e => Err(e)
  }
  assert_true(res1 is Err(_))

  let reserved =
    #|#proto.message
    #|pub struct Reserved {
    #|  #proto.field(tag="19000")
    #|  a : Int32
    #|}
  let res2 : Result[String, Error] = Ok(
    @gen.render(@codegen.ProtoGenerator::new(), [("res.mbt", reserved)]),
  ) catch {
    e => Err(e)
  }
  assert_true(res2 is Err(_))
}
