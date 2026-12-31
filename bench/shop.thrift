/** What the benchmark's three programs carry: an order of a café. */
enum Status { NEW = 0, PAID = 1, READY = 2 }

struct Line {
  1: string item
  2: i32 cents
  3: list<string> notes
}

struct Order {
  1: string id
  2: string city
  3: list<Line> lines
  4: Status status
  5: bool paid
  6: double weight
  7: map<string, i32> stock
  8: i64 number
}

service Shop {
  Order put(1: Order order)
}
