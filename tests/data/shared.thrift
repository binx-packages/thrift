/** What the shop and the kitchen both use. */
namespace * shop.shared

/** Canadian cents. */
typedef i64 Cents

enum Size {
  SMALL = 1,
  LARGE = 2,
}

struct Money {
  1: Cents amount;
  2: string currency = "CAD";
}

exception Closed {
  1: string message;
  2: i32 opens_at;
} (binx.kind = "Unavailable")

service Health {
  string ping(1: string word);
}
