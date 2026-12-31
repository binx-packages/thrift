// The benchmark's program in Rust: see ../../bench.bx.
mod shop;

use shop::{Line, Order, ShopSyncClient, ShopSyncHandler, ShopSyncProcessor, Status, TShopSyncClient};
use std::collections::BTreeMap;
use std::time::{Duration, Instant};
use thrift::protocol::{
    TBinaryInputProtocol, TBinaryInputProtocolFactory, TBinaryOutputProtocol,
    TBinaryOutputProtocolFactory, TCompactInputProtocol, TCompactOutputProtocol, TInputProtocol,
    TOutputProtocol, TSerializable,
};
use thrift::server::TServer;
use thrift::transport::{
    TFramedReadTransport, TFramedReadTransportFactory, TFramedWriteTransport,
    TFramedWriteTransportFactory, TIoChannel, TTcpChannel,
};
use thrift::OrderedFloat;

fn line(item: &str, cents: i32, notes: &[&str]) -> Line {
    Line::new(item.to_string(), cents, notes.iter().map(|n| n.to_string()).collect::<Vec<_>>())
}

fn order() -> Order {
    let stock: BTreeMap<String, i32> =
        [("latte", 40), ("croissant", 12), ("crêpe", 7)].iter().map(|(k, v)| (k.to_string(), *v)).collect();
    Order::new(
        "20261231-0042".to_string(),
        "Montreal".to_string(),
        vec![line("latte", 525, &["no sugar", "hot"]), line("croissant", 425, &[]), line("crêpe", 850, &["maple syrup"])],
        Status::PAID,
        true,
        OrderedFloat(0.82),
        stock,
        1048577,
    )
}

// ---------------------------------------------------------------- bytes

fn encode(compact: bool, o: &Order, out: &mut Vec<u8>) {
    out.clear();
    if compact {
        let mut p = TCompactOutputProtocol::new(out);
        o.write_to_out_protocol(&mut p).unwrap();
        p.flush().unwrap();
    } else {
        let mut p = TBinaryOutputProtocol::new(out, true);
        o.write_to_out_protocol(&mut p).unwrap();
        p.flush().unwrap();
    }
}

fn decode(compact: bool, data: &[u8]) -> Order {
    if compact {
        let mut p = TCompactInputProtocol::new(data);
        Order::read_from_in_protocol(&mut p as &mut dyn TInputProtocol).unwrap()
    } else {
        let mut p = TBinaryInputProtocol::new(data, true);
        Order::read_from_in_protocol(&mut p as &mut dyn TInputProtocol).unwrap()
    }
}

fn bytes(compact: bool, times: usize) {
    let mut o = order();
    let mut data = Vec::with_capacity(1024);
    encode(compact, &o, &mut data);
    let size = data.len();

    let began = Instant::now();
    for i in 0..times {
        o.number = Some(i as i64);
        encode(compact, &o, &mut data);
    }
    let write = began.elapsed();

    let began = Instant::now();
    let mut sum = 0;
    for _ in 0..times {
        sum += decode(compact, &data).number.unwrap() as usize;
    }
    let read = began.elapsed();
    assert_eq!(sum, times * (times - 1));
    println!("{} {} {}", write.as_nanos() / times as u128, read.as_nanos() / times as u128, size);
}

// ---------------------------------------------------------------- calls

struct Handler;

impl ShopSyncHandler for Handler {
    fn handle_put(&self, order: Order) -> thrift::Result<Order> {
        Ok(order)
    }
}

// The library's server gives each connection a thread, of so many.
fn serve(port: u16) {
    TServer::new(
        TFramedReadTransportFactory::new(),
        TBinaryInputProtocolFactory::new(),
        TFramedWriteTransportFactory::new(),
        TBinaryOutputProtocolFactory::new(),
        ShopSyncProcessor::new(Handler),
        128,
    )
    .listen(("127.0.0.1", port))
    .unwrap();
}

fn load(port: u16, callers: usize, seconds: u64) {
    let last = Instant::now() + Duration::from_secs(seconds);
    let run: Vec<_> = (0..callers)
        .map(|_| {
            std::thread::spawn(move || {
                let mut channel = TTcpChannel::new();
                channel.open(("127.0.0.1", port)).unwrap();
                let (read, write) = channel.split().unwrap();
                let mut client = ShopSyncClient::new(
                    TBinaryInputProtocol::new(TFramedReadTransport::new(read), true),
                    TBinaryOutputProtocol::new(TFramedWriteTransport::new(write), true),
                );
                let o = order();
                let mut took = Vec::new();
                let mut now = Instant::now();
                while now < last {
                    assert_eq!(client.put(o.clone()).unwrap().lines.unwrap().len(), 3);
                    let then = Instant::now();
                    took.push((then - now).as_micros() as u64);
                    now = then;
                }
                took
            })
        })
        .collect();
    let mut all: Vec<u64> = run.into_iter().flat_map(|t| t.join().unwrap()).collect();
    all.sort();
    println!("{} {} {}", all.len() as u64 / seconds, all[all.len() / 2], all[all.len() * 99 / 100]);
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let n = |i: usize| args[i].parse::<usize>().unwrap();
    match args[1].as_str() {
        "bytes" => bytes(args[2] == "compact", n(3)),
        "serve" => serve(n(2) as u16),
        _ => load(n(2) as u16, n(3), n(4) as u64),
    }
}
