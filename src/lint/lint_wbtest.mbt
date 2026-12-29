///|
fn compile_src(name : String, src : String) -> @reflect.FileDescriptor raise {
  let proto = @parser.parse(name, src)
  @desc.build_file(proto)
}

///|
fn has_rule(violations : Array[Violation], rule : String) -> Bool {
  for v in violations {
    if v.rule == rule {
      return true
    }
  }
  false
}

///|
test "format_proto preserves comments and is idempotent" {
  let messy = "syntax = \"proto3\";\n\n// lead\nmessage Foo {\nstring id = 1; // trail\n}\n"
  let once = format_proto(messy)
  let twice = format_proto(once)
  assert_eq(once, twice)
  assert_true(once.contains("  string id = 1; // trail"))
  assert_true(once.contains("// lead"))
}

///|
test "lint_files flags naming and enum-zero violations" {
  let fd = compile_src(
    "bad.proto", "syntax = \"proto3\";\npackage BadPkg;\nenum status {\n  bad_val = 1;\n}\nmessage user_info {\n  string FirstName = 1;\n}\nservice user_svc {}\n",
  )
  let v = lint_files([fd])
  assert_true(has_rule(v, "PACKAGE_LOWER_SNAKE"))
  assert_true(has_rule(v, "ENUM_PASCAL_CASE"))
  assert_true(has_rule(v, "ENUM_VALUE_UPPER_SNAKE_CASE"))
  assert_true(has_rule(v, "ENUM_ZERO_VALUE"))
  assert_true(has_rule(v, "MESSAGE_PASCAL_CASE"))
  assert_true(has_rule(v, "FIELD_LOWER_SNAKE_CASE"))
  assert_true(has_rule(v, "SERVICE_PASCAL_CASE"))
}

///|
test "check_breaking catches wire and JSON breaking classes" {
  let v1 = compile_src(
    "api.proto", "syntax = \"proto3\";\npackage acme;\nenum Role {\n  ROLE_UNSPECIFIED = 0;\n  ROLE_ADMIN = 1;\n}\nmessage A { string x = 1; }\nmessage B { string y = 1; }\nmessage User {\n  reserved 99;\n  int32 id = 1;\n  int32 age = 2;\n  string name = 3;\n  int32 gone = 4;\n  repeated int32 tags = 5;\n  A sub = 6;\n  oneof choice { string email = 7; }\n}\nservice Users {\n  rpc Get(User) returns (User);\n  rpc Delete(User) returns (User);\n}\n",
  )
  let v2 = compile_src(
    "api.proto", "syntax = \"proto3\";\npackage acme;\nenum Role {\n  ROLE_UNSPECIFIED = 0;\n}\nmessage A { string x = 1; }\nmessage B { string y = 1; }\nmessage User {\n  fixed32 id = 1;\n  int32 age = 20;\n  string full_name = 3;\n  repeated int32 tags = 5 [packed = false];\n  B sub = 6;\n  string email = 7;\n}\nservice Users {\n  rpc Get(User) returns (User);\n}\n",
  )
  let violations = check_breaking(against=[v1], current=[v2])
  assert_true(has_rule(violations, "ENUM_VALUE_NO_DELETE"))
  assert_true(has_rule(violations, "RESERVED_NUMBER_NO_DELETE"))
  assert_true(has_rule(violations, "FIELD_NO_CHANGE_WIRE_TYPE"))
  assert_true(has_rule(violations, "FIELD_NO_CHANGE_NUMBER"))
  assert_true(has_rule(violations, "FIELD_NO_DELETE_WITHOUT_RESERVE"))
  assert_true(has_rule(violations, "FIELD_NO_CHANGE_NAME"))
  assert_true(has_rule(violations, "FIELD_NO_CHANGE_PACKED"))
  assert_true(has_rule(violations, "FIELD_NO_CHANGE_MESSAGE_TYPE"))
  assert_true(has_rule(violations, "ONEOF_NO_MOVE_FIELD"))
  assert_true(has_rule(violations, "RPC_NO_DELETE"))
}

///|
test "check_breaking flags deleted file, message, enum, service, cardinality" {
  let v1 = compile_src(
    "gone.proto", "syntax = \"proto3\";\nmessage M { int32 a = 1; }\nenum E { E_UNSPECIFIED = 0; }\nservice S {}\n",
  )
  let v2_empty = compile_src("gone.proto", "syntax = \"proto3\";\n")
  let v_msg = check_breaking(against=[v1], current=[v2_empty])
  assert_true(has_rule(v_msg, "MESSAGE_NO_DELETE"))
  assert_true(has_rule(v_msg, "ENUM_NO_DELETE"))
  assert_true(has_rule(v_msg, "SERVICE_NO_DELETE"))
  let v_file = check_breaking(against=[v1], current=[])
  assert_true(has_rule(v_file, "PACKAGE_NO_DELETE"))
  let c1 = compile_src(
    "c.proto", "syntax = \"proto3\";\nmessage C { int32 a = 1; }\n",
  )
  let c2 = compile_src(
    "c.proto", "syntax = \"proto3\";\nmessage C { repeated int32 a = 1; }\n",
  )
  assert_true(
    has_rule(
      check_breaking(against=[c1], current=[c2]),
      "FIELD_NO_CHANGE_CARDINALITY",
    ),
  )
}
