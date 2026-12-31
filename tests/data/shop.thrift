/**
 * A café's orders.
 */
include "shared.thrift"

namespace go shop.v1
cpp_include "<vector>"

typedef list<string> Notes
typedef uuid OrderId

/** Where an order is. */
enum Status {
  STATUS_NEW = 0,
  /** The card was charged. */
  STATUS_PAID,
  STATUS_READY = 7,
  STATUS_LATE = -1
}

struct Line {
  1: required string item,
  2: i32 cents,
  3: shared.Size size = shared.Size.SMALL,
  4: optional Notes notes
}

union Payment {
  1: i64 cash,
  2: string card,
  3: Line swap,
}

struct Order {
  1: required OrderId id
  2: string city = "Montreal"
  3: list<Line> lines
  4: Status status
  5: shared.Money total
  6: optional Payment payment
  7: bool paid
  8: optional bool gift
  9: double weight
  10: binary photo
  11: set<string> tags
  12: map<string, i32> stock
  13: i8 tiny
  14: i16 small
  15: optional string note = "ring the bell"
  16: map<Status, Notes> history
  17: map<shared.Money, i32> change
  100: i64 number
}

const i32 MAX_LINES = 50
const string CITY = "Montr\"éal\" {H2X}"
const double GST = 0.05
const list<string> CITIES = ["Montreal", 'Quebec', "Laval"]
const map<string, i64> PRICES = {"latte": 525, "bagel": 325}
const map<Status, string> WORDS = {Status.STATUS_PAID: "paid", Status.STATUS_LATE: "late"}
const Line FIRST = {"item": "latte", "size": shared.Size.LARGE}
const binary MAGIC = "BX\n"
const Status USUAL = Status.STATUS_PAID
const i32 SAME = MAX_LINES
const set<i8> SMALL_ONES = [1, 2, -128]
const uuid NOBODY = "00000000-0000-0000-0000-00000000000A"
const map<shared.Money, bool> KNOWN = {{"amount": 5}: true}
const Payment CASH = {"cash": 500}
const bool OPEN = true
const i64 LEAST = -9223372036854775808
const double WHOLE = 3

/** Every way of putting values together. */
struct Everything {
  1: list<list<bool>> flags
  2: map<i32, map<i64, set<uuid>>> deep
  3: set<list<i16>> sets
  4: list<map<bool, double>> odd
  5: map<binary, binary> blobs
  6: list<Payment> payments
  7: set<Status> states
  8: optional Everything inside
  -3: i32 below
  20: map<uuid, double> by_id
  21: list<binary> photos
  22: set<shared.Money> coins
}

struct Strict {
  1: required Line line
  2: required bool sure
  3: required shared.Size size
  4: required i32 count = 3
}

/** An older Order: it has fewer fields, and one of another kind. */
struct OldOrder {
  1: string id
  4: string status
}

exception NotFound {
  1: string id
}

exception SoldOut {
  1: string item
  2: i32 left
  3: optional string reason
} (message = "reason", binx.kind = "Conflict")

service Shop extends shared.Health {
  /** One order, by its number. */
  Order getOrder(1: OrderId id) throws (1: NotFound missing, 2: shared.Closed closed)
  void saveOrder(1: Order order, 2: bool again = true) throws (1: SoldOut sold_out)
  i32 count()
  oneway void visit(1: string page)
  list<Status> many(1: i8 a, 2: i16 b, 3: i32 c, 4: i64 d, 5: string e, 6: bool f, 7: double g, 8: Status h)
  string type(1: string match, 2: string w)
}
