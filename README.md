# thrift

[Apache Thrift](https://thrift.apache.org) for [BinX](https://github.com/binx-lang/compiler), written in BinX. You describe types and services in a `.thrift` file, and programs in different languages call each other by it. This package makes the BinX code from that file, and has the clients and the servers: binary, compact and JSON protocols, framed, buffered, header and HTTP transports, TLS, and limits on everything a stranger can send. It's checked against the official Go library, byte by byte and call by call.

```sh
binx add github.com/binx-packages/thrift
```

## From a .thrift file to a program

`shop.thrift`:

```thrift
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
  Order get_order(1: i64 id) throws (1: NoOrder missing)
  i64 add_order(1: Order order)
  oneway void visit(1: string page)
}
```

Copy [`tools/generate.bx`](tools/generate.bx) into your project's `tools/` folder once, and run it after each change of the file:

```sh
binx run tools/generate.bx --out src shop.thrift
```

It writes `src/shop_thrift.bx`, and a file for each `.thrift` file that this one includes (`--include folder` says where else to look for those). Commit them: whoever builds your program doesn't need the tool.

The program is yours because a package gets no permission to read and write your files. It gives `thrift.generate` two functions that do it. `thrift.Wanted(files, folders: [...], out: "src")` says what to make, and the answer, a `thrift.Made`, has the `files` that were written and the `warnings`.

A server has a function for each method:

```
import shop_thrift.{Order, ShopServer}
import thrift

fn get_order(_c: thrift.Call, id: Int) -> Order! {
  if id != 12 {
    return shop_thrift.NoOrder("there is no order {id}").failure()
  }
  Order(id: 12, lines: [shop_thrift.Line("latte", 525)])
}

fn main() -> ! {
  let shop = ShopServer(
    get_order: get_order,
    add_order: fn(_c, order: Order) -> Int! { order.lines.len() },
    visit: fn(_c, _page) -> ! {},
  )
  thrift.server().service(shop_thrift.shop_service(shop)).serve(9090)
}
```

A client calls them:

```
import shop_thrift
import thrift

fn main() -> ! {
  let shop = shop_thrift.shop_client(thrift.connect("127.0.0.1:9090")?)
  let order = shop.get_order(12)
  print("{order.city}: {order.lines[0].item}")
}
```

Whole programs to copy are in [`examples/`](examples).

## What becomes of each thing

| In the .thrift file | In BinX |
|---|---|
| `bool`, `string`, `binary`, `double` | `Bool`, `String`, `Bytes`, `Float` |
| `i8` (or `byte`), `i16`, `i32`, `i64` | `Int`; one that doesn't fit isn't sent |
| `uuid` | `String`, `"550e8400-e29b-41d4-a716-446655440000"`, checked when it's sent. An empty one is all zeros |
| `list<T>` | `List[T]` |
| `set<T>` | `List[T]`; the same value twice is refused when it's sent, and dropped when it's read |
| `map<K, V>` | `Map[K, V]` when the key is a text, a uuid or a whole number (`i8` to `i64`). An enum as a key is its number. With any other key: `List[thrift.Entry[K, V]]`, each with a `key` and a `value` |
| `enum Status { PAID = 1 }` | `enum Status` with `StatusPaid`, and `StatusUnlisted(number)` for one that a newer program sent. `.number()`, `.name()`, `status_from_number(1)`, `status_from_name("PAID")` |
| `struct Order` | `type Order`. A field with nothing given has its default, or `0`, `""`, `false`, `[]` |
| `optional` | `T?`, `none` when it's missing. With a default it has that when it's missing: `none` can't be sent |
| `required` | The value has to be given, and a message without it is refused |
| `union Payment` | `enum Payment` with a case for each field, `PaymentCash(500)`, and `PaymentUnlisted(id)` |
| `exception NoOrder` | `type NoOrder`; see [Exceptions](#exceptions) |
| `const`, `typedef` | `let` of the same name (a function when there are `binary` values in it); the type itself |
| `service A extends B` | Both services' methods |
| `include "money.thrift"` | A module of its own, `money_thrift`, that this one imports |
| `namespace binx shop.api` | The module's name: `shop_api.bx` |
| `/** ... */` | A comment above what it's about |

A name that BinX uses for something else gets a `_` at its end (`match_`, `NotFound_`). The wire has the names of the .thrift file.

A method with more than seven arguments takes them in one value, `ShopManyArgs(...)`.

A few files that the official compiler takes with a warning, or without one, are refused with the line and the reason: a field without a number, a number or a name that comes twice, a constant that doesn't fit its type, structs that need each other without an end, a method that throws something else than an exception.

## Bytes without a service

Each struct, union and exception goes to bytes and back by itself, for a file, a queue or a cache:

```
let data = order.encode()?                              // the binary protocol
let small = order.encode_as("compact")?                 // or "binary", "json", "simple json"
let same = shop_thrift.decode_order(data)?
let again = shop_thrift.decode_order_as(small, "compact")?
print(order.json()?)                                    // {"id":12,"city":"Montreal",...}
```

`"json"` is Thrift's own JSON, with the fields' numbers, which every Thrift library reads. `"simple json"`, which `json()` gives, has the fields' names, for people and for programs without Thrift. It says too little to be read back, and it's plain JSON, as the Java and Python libraries write it.

With other limits than the usual ones: `shop_thrift.read_order(thrift.reader_with(data, "binary", thrift.Limits(max_message: 1_000))?)`.

## Protocols and transports

A server of this package needs no setting: it sees what each client speaks, and answers the same way. A client has to speak what its server does.

```
let shop = thrift.dial("shop.test:9090").protocol("compact").transport("header").zlib().connect()?
```

| Protocol | |
|---|---|
| `"binary"` | The usual one, which every library has |
| `"compact"` | Smaller: short numbers take one byte |
| `"json"` | Thrift's JSON |
| `"old binary"` | Binary messages without a version, from before 2008. A server takes them after `.old_clients()` |

| Transport | |
|---|---|
| `"framed"` | Each message after its length. The usual one |
| `"buffered"` | One message after the other |
| `"header"` | Framed, with headers beside each message (THeader). For `"binary"` and `"compact"` |
| `"http"` | Chosen by the address: `thrift.dial("https://shop.test/thrift")` |

`.zlib()` compresses each message in the header transport, and the whole connection in `"framed"` and `"buffered"` (TZlibTransport).

| Address | |
|---|---|
| `"shop.test:9090"`, `"[::1]:9090"` | TCP |
| `"tls://shop.test:9090"` | TLS |
| `"unix:/run/shop.sock"` | A Unix socket |
| `"http://..."`, `"https://..."` | HTTP |

## The client

`thrift.connect(address)` has the usual settings. `thrift.dial(address)` takes others, and ends with `.connect()`, which opens the first connection, or `.lazy()`, which leaves that to the first call.

| Setting | Without it | |
|---|---|---|
| `.protocol("compact")` | `"binary"` | |
| `.transport("header")` | `"framed"` | |
| `.zlib()` | no | Compresses |
| `.timeout(ms)` | 30 seconds | For a whole call, waiting for a connection included |
| `.connect_timeout(ms)` | 10 seconds | With TLS's handshake |
| `.connections(n)` | 10 | How many at once. Each carries one call at a time; one more waits for its turn |
| `.idle(ms)` | 60 seconds | How long a connection may wait for its next call and still be used |
| `.limits(thrift.Limits(...))` | see [Limits](#limits) | What one answer may ask for |
| `.with_ca("ca.pem")` | the system's | Trusts this certificate authority |
| `.with_cert("client.pem", "client.key")` | none | Shows this certificate |
| `.public_only()` | no | Refuses a server on a private network: for an address that a stranger gave |
| `.header("name", "value")` | none | Goes with every call (header and HTTP transports) |
| `.on_headers(fn(method, headers) { ... })` | nothing | Told of the headers of each answer |
| `.around(fn(method, next) { ... })` | nothing | Runs around every call: `next()` makes it |

What `connect` gives is a `thrift.Client`, which `shop_client(...)` puts the methods on. Any number of processes can use the same one.

| | |
|---|---|
| `client.of("Shop")` | For one service of a server that has several (multiplexed) |
| `client.within(ms)` | The same connections with another time limit |
| `client.with_header("city", "Laval")` | The same connections with one more header |
| `client.try_out()` | Opens a connection, to know whether the server is there. Not over HTTP |
| `client.close()` | Closes the connections. Calls after it fail |

A call that failed isn't sent again: the server may have done its work. Do it yourself where that's no harm:

```
let c = thrift.dial("127.0.0.1:9090").around(fn(method, next) -> thrift.Reader! {
  let answer: thrift.Reader! = next() catch Unavailable(e) {
    if method != "get_order" {
      return e
    }
    next()
  }
  answer
}).connect()?
```

## The server

```
thrift.server()
  .service(shop_thrift.shop_service(shop))
  .service(health_thrift.health_service(health))
  .default_service("Shop")
  .on_failure(fn(c, e) { print("{c.method}: {e.message}") })
  .serve(9090)
```

| Setting | Without it | |
|---|---|---|
| `.service(s)` | | Adds a service. With several, a client says which one it calls |
| `.default_service("Shop")` | none | The one for clients that don't say, when there are several |
| `.around(fn(c, next) { ... })` | nothing | Runs around every call: `next(c)` answers it, a failure instead refuses it. The first one added is the outermost |
| `.on_failure(fn(c, e) { ... })` | nothing | Told of every failure that isn't in the .thrift file, with all it says: for a log |
| `.show_failures()` | no | Clients read what a `Failed` or an `Unavailable` says |
| `.old_clients()` | no | Takes messages without a version |
| `.limits(thrift.Limits(...))` | see [Limits](#limits) | What one message may ask for |
| `.connections(net.Limits(...))` | 10,000, and 100 from one address | How many at once, and how slow |
| `.memory("1 GB")` | `"1 GB"` | What all calls together may take |
| `.idle(ms)` | 10 minutes | Silence between two calls |
| `.patience(ms)` | 60 seconds | For a message to arrive once it began, and for an answer to be taken |
| `.grace(ms)` | 10 seconds | For the calls under way when the server stops |
| `.with_tls("server.pem", "server.key")` | no TLS | |
| `.require_clients("ca.pem")` | anybody | Only clients with a certificate from this authority |
| `.at("127.0.0.1")` | every address | Listens on this one only |

`.serve(port)` runs until the program gets TERM or INT, and lets the calls under way end. `.start(port)` runs in the background and gives a `thrift.Running`: its `port` (with `start(0)`, the free one it found), `stop()`, `stop_now()`, `wait()`, `stop_on_signal()` and `clients()`, how many are connected. `.start_unix("/run/shop.sock", net.OnlyMe)` serves on a Unix socket.

Over HTTP, `.handler()` gives what a route needs, beside the rest of a web application:

```
let app = http.routes().post("/thrift", server.handler()?)
app.serve(8080)
```

Each handler gets the call first, a `thrift.Call`:

| | |
|---|---|
| `c.address` | Where the client connected from |
| `c.subject` | Whose certificate it showed (`.require_clients`) |
| `c.service`, `c.method`, `c.oneway` | What it asks for |
| `c.protocol`, `c.transport` | How |
| `c.header("city")` | A header, whatever its capitals; `""` when it didn't come |
| `c.set_header("oven", "hot")` | A header for the answer |
| `c.left()` | Whether the client went away, so that long work can stop. Always `false` over HTTP |

Each connection is a process of its own. A handler that panics ends that connection, and nobody else's.

## Exceptions

An exception of the .thrift file travels as a failure of BinX, and comes out as itself:

```
return shop_thrift.NoOrder("there is no order {id}").failure()      // in the server

match shop.get_order(42) {                                          // in the client
  ok(order) -> print(order.city)
  err(e) -> match shop_thrift.no_order_of(e) {
    some(x) -> print(x.message)
    none -> return e
  }
}
```

`(binx.kind = "NotFound")` after the exception says which kind of failure it is, so that `catch NotFound` finds it: `NotFound`, `Invalid`, `Unauthorized`, `Forbidden`, `Conflict`, `Unavailable` or `Failed`. Without it, an exception that has the name of a kind is of that kind, and any other is `Failed`. `(message = "reason")` says which field is the message.

For a failure that isn't in the file, the client gets a general one. `thrift.problem_of(e)` says why: `UnknownMethod`, `WrongMessage`, `WrongMethod`, `WrongSequence`, `NoAnswer`, `Internal`, `BadCall`, `WrongTransform`, `WrongProtocol`, `WrongClient` or `Unknown`, or `none` when no server said anything.

What a client reads: `NotFound`, `Invalid`, `Unauthorized`, `Forbidden` and `Conflict` are about its call, and keep their message. `Failed` and `Unavailable` are about your server and may name a table, a host or a file, so the client reads "internal error" and `.on_failure` gets all of it.

## Rules and secrets beside a field

```thrift
struct Account {
  1: string user (vt.min_size = "2", vt.max_size = "20")
  2: string password (binx.sensitive = "true")
  3: list<string> tags (vt.max_size = "5", vt.elem.prefix = "#")
  4: i32 least = 0
  5: i32 most = 10 (vt.ge = "$least")
}
```

The rules are checked when a value is sent and when it's read, and by `account.check()`. A value that breaks one fails with `Invalid`, and `e.fields` names the field.

| Rule | For |
|---|---|
| `vt.eq` (or `vt.const`), `vt.ne`, `vt.in`, `vt.not_in` | Numbers, texts, bools, enums: `vt.in = "[1, 2]"` |
| `vt.lt`, `vt.le`, `vt.gt`, `vt.ge` | Numbers |
| `vt.min_size`, `vt.max_size` | Bytes of a text or a binary value, values in a list, set or map |
| `vt.prefix`, `vt.suffix`, `vt.contains`, `vt.not_contains` | Texts |
| `vt.defined_only = "true"` | Enums: no `Unlisted` |
| `vt.not_nil = "true"` | Optional fields: it has to be there |
| `vt.elem.`, `vt.key.`, `vt.value.` before any of these | What is in a list, set or map |
| `vt.skip = "true"` | None of the field's rules |

`"$least"` is another field, `"@len($name)"` its size. `vt.pattern` is refused when the code is made: this package has no patterns to check it with.

A field with `binx.sensitive = "true"` doesn't show when the value is printed or logged. It's sent like any other.

## Limits

Whoever sends a message writes the sizes in it, and may lie. So nothing in a message is believed: a size is compared with the bytes that are there before any memory is taken, and what the values take is counted as they are made. These limits are on from the start, for servers and for clients:

| `thrift.Limits(...)` | | Why |
|---|---|---|
| `max_message` | 16,384,000 bytes | A frame that says it has 2 GB; a message without an end; a few compressed bytes that become gigabytes |
| `max_memory` | 64,000,000 bytes | An empty struct is one byte on the wire and a hundred in memory: a small message with millions of them |
| `max_depth` | 64 | Structs inside structs without an end, also in fields that nobody knows |
| `max_headers` | 65,536 bytes | Thousands of headers |

To raise one: `.limits(thrift.Limits(max_message: 100_000_000, max_memory: 400_000_000))`. A server does that work for every client that connects, so raise it as far as your messages need and no further. The failure says which limit it was, and `e.fields["limit"]` has its name.

And for a server:

- **Silence, and one byte now and then**, keep a place for `.idle` and `.patience` at most.
- **One visitor** has 100 connections, all of them 10,000. Addresses of private networks aren't counted one by one, because a load balancer has one: `net.Limits(per_visitor: 100, private_addresses: true)` counts them too.
- **All messages together** may take 1 GB (`.memory`). Above it, the connection that takes the most is ended.
- **A field that comes twice** in a struct is refused: two programs could each believe another one of the two.
- **An answer to another call**, to another method, or more than the answer closes the client's connection: it's never taken for the next call's.
- **Header values are secrets.** A server, or a proxy on the way, can repeat what it was sent. A client takes the values of its headers out of every failure's message and fields, and out of an exception's bytes, where stars take their place. Values under 4 bytes aren't hidden.
- **The address** in a message has no password and no path.
- **HTTP** answers from another address aren't followed.

TLS checks the server's certificate and name always. There is no setting to turn that off.

`Limits`, `connections` and the rest say nothing about who may call. For that there are `.require_clients`, or a key in a header that `.around` checks. Compare it with `crypto.equal`, which takes the same time wherever a wrong key differs (`key` is a `Bytes` here):

```
.around(fn(c, next) -> thrift.Writer! {
  if not crypto.equal(c.header("key").to_bytes(), key) {
    return Unauthorized("no key")
  }
  next(c)
})
```

## Without generated code

`thrift.writer(protocol)` and `thrift.reader(data, protocol)` are what the generated code calls, and `thrift.Service`, `thrift.Method` and `thrift.Client`'s `begin`, `ask`, `tell` and `hide` what a service is made of. Read a generated file to see them at work. `thrift.exception`, `exception_in`, `no_answer` and `bad_call` are there for it too.

## Speed

An order of a café with three lines ([bench/shop.thrift](bench/shop.thrift)), on an Apple M1 that had other work too. The median of 5 rounds, the programs taking turns. "Tuned" is the same program built with `--unchecked --no-preempt`.

To bytes and back, in nanoseconds:

| | BinX | BinX tuned | Go (thrift 0.24) | Rust (thrift 0.25) |
|---|--:|--:|--:|--:|
| Binary, write | 570 | 578 | 756 | **429** |
| Binary, read | 1,455 | 1,448 | 1,428 | **652** |
| Compact, write | 628 | 606 | 839 | **536** |
| Compact, read | 1,505 | 1,475 | 1,077 | **684** |

Calls that carry the order there and back, 32 callers, framed binary. The servers were all called by the same Go program, the clients all called the same Go server:

| | BinX | BinX tuned | Go | Rust |
|---|--:|--:|--:|--:|
| Server, calls/s | 70,319 | **72,717** | 61,302 | 62,051 |
| Server, p99 | 1.6 ms | **1.4 ms** | 2.8 ms | 2.4 ms |
| Server, memory | 13 MB | 14 MB | 20 MB | **5 MB** |
| Client, calls/s | 61,058 | 62,053 | 61,676 | **62,582** |

Reading is where this package is slowest: about twice Rust's time. The Rust crate's server gives each connection a thread, and takes as many as it has threads (128 here). `bench/run.sh` runs all of it (it needs Go and Rust).

## What is left out

- The header transport's snappy and HMAC transforms, which the official Go library doesn't have either. A message with one is refused, and the failure says which.
- The preset dictionaries of zlib.
- SASL, which the official Go and Rust libraries don't have either. Use TLS with certificates.
- Annotations of other languages (`go.tag`, `cpp.type`, ...) are read and have no effect. So do `cpp_include` and the namespaces of other languages.

## Tests

`./test.sh` runs the tests, with every line of the package and of the code it made for them. They change every byte of every message, and attack each limit above. `sh interop/run.sh` has this package and the official Go library call each other in every protocol and transport that both have, and compares bytes (it needs Go).

## License

Apache-2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
