/** A café's orders. */

enum Status {
  NEW = 0
  PAID = 1
  READY = 2
}

struct Line {
  1: required string item
  2: i32 cents
}

struct Order {
  1: i64 id
  2: string city = "Montreal"
  3: list<Line> lines
  4: Status status
  5: optional string note
}

exception NoOrder {
  1: string message
} (binx.kind = "NotFound")

service Shop {
  /** One order, by its number. */
  Order get_order(1: i64 id) throws (1: NoOrder missing)
  i64 add_order(1: Order order)
  /** Nobody waits for an answer. */
  oneway void visit(1: string page)
}
