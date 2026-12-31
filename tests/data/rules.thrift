/** Every rule that a field can have. */
enum Level { LOW = 1, HIGH = 5 }

struct Checked {
  1: string name = "latte" (vt.min_size = "2", vt.max_size = "10", vt.ne = "nobody")
  2: i32 count = 1 (vt.gt = "0", vt.le = "$most")
  3: i32 most = 5
  4: list<string> tags (vt.max_size = "2", vt.elem.prefix = "#", vt.elem.min_size = "2")
  5: map<string, i32> stock (vt.key.not_contains = " ", vt.value.ge = "0")
  6: optional string note (vt.contains = "please", vt.suffix = "!")
  7: Level level = Level.LOW (vt.defined_only = "true", vt.not_in = "[HIGH]")
  8: double weight = 1 (vt.lt = "2.5", validate.in = "[1, 2]")
  9: bool agreed = true (vt.const = "true")
  10: optional Level needed (vt.not_nil = "true", vt.eq = "HIGH")
  11: map<Level, Level> levels (vt.key.in = "[Level.LOW, 5]", vt.value.eq = "1")
  12: i64 length = 3 (vt.lt = "@len($name)")
  13: string sign = "$name" (vt.eq_escape = "$name", other.thing = "x")
  14: i32 free = 7 (vt.lt = "1", vt.skip = "true")
  15: set<list<i32>> deep (vt.elem.elem.gt = "0", vt.elem.min_size = "1")
  16: map<Level2, i8> odd (vt.value.gt = "0")
}

struct Level2 {
  1: i32 n
}

struct Account {
  1: string user
  2: string password (binx.sensitive = "true")
}
