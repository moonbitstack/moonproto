///|
fn main {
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
  try {
    let code = @gen.render(@codegen.ProtoGenerator::new(), [("user.mbt", src)])
    println("generated \{code.length()} bytes")
    println(code)
  } catch {
    err => println("codegen error: \{err}")
  }
}
