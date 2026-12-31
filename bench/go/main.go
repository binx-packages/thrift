// The benchmark's program in Go: see ../bench.bx.
package main

import (
	"context"
	"fmt"
	"os"
	"sort"
	"strconv"
	"sync"
	"time"

	"shopbench/shop"

	"github.com/apache/thrift/lib/go/thrift"
)

func order() *shop.Order {
	return &shop.Order{
		ID:   "20261231-0042",
		City: "Montreal",
		Lines: []*shop.Line{
			{Item: "latte", Cents: 525, Notes: []string{"no sugar", "hot"}},
			{Item: "croissant", Cents: 425, Notes: []string{}},
			{Item: "crêpe", Cents: 850, Notes: []string{"maple syrup"}},
		},
		Status: shop.Status_PAID,
		Paid:   true,
		Weight: 0.82,
		Stock:  map[string]int32{"latte": 40, "croissant": 12, "crêpe": 7},
		Number: 1048577,
	}
}

func number(at int) int {
	n, err := strconv.Atoi(os.Args[at])
	check(err)
	return n
}

func check(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}

var conf = &thrift.TConfiguration{}

func bytes(protocol string, times int) {
	ctx := context.Background()
	var factory thrift.TProtocolFactory = thrift.NewTBinaryProtocolFactoryConf(conf)
	if protocol == "compact" {
		factory = thrift.NewTCompactProtocolFactoryConf(conf)
	}
	// The library's own fast way: one buffer and one protocol, used again.
	out := thrift.NewTMemoryBufferLen(1024)
	writer := &thrift.TSerializer{Transport: out, Protocol: factory.GetProtocol(out)}
	in := thrift.NewTMemoryBufferLen(1024)
	reader := &thrift.TDeserializer{Transport: in, Protocol: factory.GetProtocol(in)}

	o := order()
	data, err := writer.Write(ctx, o)
	check(err)
	size := len(data)

	began := time.Now()
	for i := 0; i < times; i++ {
		o.Number = int64(i)
		data, err = writer.Write(ctx, o)
		check(err)
	}
	write := time.Since(began)

	began = time.Now()
	sum := 0
	for i := 0; i < times; i++ {
		back := &shop.Order{}
		check(reader.Read(ctx, back, data))
		sum += int(back.Number)
	}
	read := time.Since(began)
	if sum != times*(times-1) {
		panic("the last number, each time")
	}
	fmt.Println(write.Nanoseconds()/int64(times), read.Nanoseconds()/int64(times), size)
}

type handler struct{}

func (handler) Put(_ context.Context, o *shop.Order) (*shop.Order, error) { return o, nil }

func serve(port int) {
	socket, err := thrift.NewTServerSocket(fmt.Sprintf("127.0.0.1:%d", port))
	check(err)
	check(thrift.NewTSimpleServer4(
		shop.NewShopProcessor(handler{}), socket,
		thrift.NewTFramedTransportFactoryConf(thrift.NewTTransportFactory(), conf),
		thrift.NewTBinaryProtocolFactoryConf(conf),
	).Serve())
}

func load(port, callers, seconds int) {
	var all []int
	var lock sync.Mutex
	var group sync.WaitGroup
	last := time.Now().Add(time.Duration(seconds) * time.Second)
	for range callers {
		group.Add(1)
		go func() {
			defer group.Done()
			socket := thrift.NewTSocketConf(fmt.Sprintf("127.0.0.1:%d", port), conf)
			transport := thrift.NewTFramedTransportConf(socket, conf)
			check(transport.Open())
			defer transport.Close()
			client := shop.NewShopClientFactory(transport, thrift.NewTBinaryProtocolFactoryConf(conf))
			o := order()
			var took []int
			for now := time.Now(); now.Before(last); {
				back, err := client.Put(context.Background(), o)
				check(err)
				if len(back.Lines) != 3 {
					panic("the same order")
				}
				then := time.Now()
				took = append(took, int(then.Sub(now).Microseconds()))
				now = then
			}
			lock.Lock()
			all = append(all, took...)
			lock.Unlock()
		}()
	}
	group.Wait()
	sort.Ints(all)
	fmt.Println(len(all)/seconds, all[len(all)/2], all[len(all)*99/100])
}

func main() {
	switch os.Args[1] {
	case "bytes":
		bytes(os.Args[2], number(3))
	case "serve":
		serve(number(2))
	default:
		load(number(2), number(3), number(4))
	}
}
