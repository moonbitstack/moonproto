// Tests for cross-file `.proto` compilation.

///|
test "compile_files resolves cross-file message and enum references" {
  let common =
    #|syntax = "proto3";
    #|package common;
    #|enum Status {
    #|  STATUS_UNSPECIFIED = 0;
    #|  STATUS_OK = 1;
    #|}
    #|message Meta {
    #|  string id = 1;
    #|}
  let api =
    #|syntax = "proto3";
    #|package api;
    #|import "common.proto";
    #|message Req {
    #|  common.Meta meta = 1;
    #|  common.Status status = 2;
    #|  optional string note = 3;
    #|}
    #|service Echo {
    #|  rpc Ping(Req) returns (Req);
    #|}
  let files = compile_files([("api.proto", api), ("common.proto", common)])
  assert_eq(files.length(), 2)
  let api_file = files[0]
  assert_eq(api_file.path, "api.proto")
  let req = api_file.messages[0]
  assert_true(req.fields[0].kind == @reflect.Kind::Message)
  assert_eq(req.fields[0].message_type, Some("common.Meta"))
  assert_true(req.fields[1].kind == @reflect.Kind::Enum)
  assert_eq(req.fields[1].enum_type, Some("common.Status"))
  assert_eq(req.fields[2].has_presence, true)
  assert_eq(api_file.services[0].methods[0].input_type, "api.Req")
}
