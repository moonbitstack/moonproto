///|
test "scan_comments records exact spans and trailing flag" {
  let src = "// header\nmessage Foo {\n  string id = 1; // inline\n  /* block */\n}\n"
  let comments = scan_comments(src)
  assert_eq(comments.length(), 3)
  assert_eq(comments[0].span.start_line, 1)
  assert_eq(comments[0].trailing, false)
  assert_eq(comments[0].text, "// header")
  assert_eq(comments[1].span.start_line, 3)
  assert_eq(comments[1].trailing, true)
  assert_eq(comments[1].text, "// inline")
  assert_eq(comments[2].span.start_line, 4)
  assert_eq(comments[2].trailing, false)
  assert_eq(comments[2].text, "/* block */")
}
