///|
fn main {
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
    #|}
  try {
    let code = @gen.render(@codegen.ProtoGenerator::new(), [("user.mbt", src)])
    println("generated \{code.length()} bytes")
    println(code)
  } catch {
    err => println("codegen error: \{err}")
  }
}
