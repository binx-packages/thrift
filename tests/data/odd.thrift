/** What other languages can't do, and names that BinX has other plans for. */
namespace binx odd.things

struct Old {
  1: string id
}

/** Maps from things that plain JSON has no keys for. */
struct Keys {
  1: map<Old, i32> structs
  2: map<list<i32>, i32> lists
  3: map<map<i32, i32>, i32> maps
}

/** More fields than one number has bits. */
struct Many {
  1: optional i32 f1
  2: optional i32 f2
  3: optional i32 f3
  4: optional i32 f4
  5: optional i32 f5
  6: optional i32 f6
  7: optional i32 f7
  8: optional i32 f8
  9: optional i32 f9
  10: optional i32 f10
  11: optional i32 f11
  12: optional i32 f12
  13: optional i32 f13
  14: optional i32 f14
  15: optional i32 f15
  16: optional i32 f16
  17: optional i32 f17
  18: optional i32 f18
  19: optional i32 f19
  20: optional i32 f20
  21: optional i32 f21
  22: optional i32 f22
  23: optional i32 f23
  24: optional i32 f24
  25: optional i32 f25
  26: optional i32 f26
  27: optional i32 f27
  28: optional i32 f28
  29: optional i32 f29
  30: optional i32 f30
  31: optional i32 f31
  32: optional i32 f32
  33: optional i32 f33
  34: optional i32 f34
  35: optional i32 f35
  36: optional i32 f36
  37: optional i32 f37
  38: optional i32 f38
  39: optional i32 f39
  40: optional i32 f40
  41: optional i32 f41
  42: optional i32 f42
  43: optional i32 f43
  44: optional i32 f44
  45: optional i32 f45
  46: optional i32 f46
  47: optional i32 f47
  48: optional i32 f48
  49: optional i32 f49
  50: optional i32 f50
  51: optional i32 f51
  52: optional i32 f52
  53: optional i32 f53
  54: optional i32 f54
  55: optional i32 f55
  56: optional i32 f56
  57: optional i32 f57
  58: optional i32 f58
  59: optional i32 f59
  60: optional i32 f60
  61: optional i32 f61
  62: optional i32 f62
  63: optional i32 f63
  64: optional i32 f64
  65: optional i32 f65
  66: optional i32 f66
  67: optional i32 f67
  68: optional i32 f68
  69: optional i32 f69
  70: optional i32 f70
  71: required string last
}

/** Constants before what they are made of, and binary ones inside. */
const Photo FRONT = {"data": "x", "size": {"wide": 4}}
const list<Photo> ALBUM = [FRONT, {"data": "y"}]
const i32 FOUR = Choice.FOUR
const map<Choice, i32> CHOICES = {Choice.FOUR: 1, 0: 2}
const list<i32> NOTHING = {}
const map<string, i32> EMPTY = []
const Error EMPTY_ERROR = {}
const uuid BARE = "{550E8400E29B41D4A716446655440000}"

struct Photo {
  1: binary data = "none"
  2: Size size
  3: optional Size shape = {"wide": 1}
  4: list<Choice> choices = [Choice.TWO, 4]
  5: Later later
}

struct Size {
  1: required i32 wide
  2: i32 high = FOUR
}

enum Choice { NONE_ = 0, TWO = 2, FOUR = 4, QUATRE = 4 }

/** An enum without a 0: a field of it may hold nothing. */
enum Later { SOON = 1 }

struct Error {
  1: string encode
  2: string json
  3: string failure
  4: string fooBar
  5: string foo_bar
  6: string if
  7: string _hidden (binx.sensitive = "true")
  8: i32 HTTPStatus
}

union Match {
  1: Error error
  2: list<Match> many
  3: Tree tree
}

struct Tree {
  1: Tree left
  2: Tree right
  3: i32 leaf
}

exception Failed {}

exception Unusual {
  1: i32 message
  2: string why
} (message = "why")

service Odd {
  string client(1: string self, 2: Choice choice, 3: Later later, 4: Error error, 5: optional i32 count = 5, 6: string w, 7: string to)
  void nothing() throws (1: Failed failed, 2: Unusual unusual)
  Odd2 fn(1: string c)
}

typedef map<string, list<Tree>> Odd2

service Empty {}

// Words that mean something in BinX, as fields, cases and methods.
struct Words {
  1: i32 none
  2: i32 null
  3: i32 nil
  4: i32 where
  5: i32 type
}

union OneWord {
  1: i32 none
  2: i32 match
}

service WordsOfBinx {
  i32 none(1: i32 none)
  i32 where(1: i32 where)
  i32 interface()
}
