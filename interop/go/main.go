// The official Go library beside this package: the same bytes, its server
// for our client, its client for our server.
//
//	go run . golden
//	go run . serve <port> <protocol> <transport>
//	go run . call <port> <protocol> <transport>
package main

import (
	"context"
	"fmt"
	"os"

	"github.com/apache/thrift/lib/go/thrift"

	"thriftcheck/gen/shop/shared"
	shop "thriftcheck/gen/shop/v1"
)

func must(err error) {
	if err != nil {
		fmt.Println("FAILED:", err)
		os.Exit(1)
	}
}

func transports(name string) (thrift.TTransportFactory, *thrift.TConfiguration) {
	conf := &thrift.TConfiguration{}
	switch name {
	case "framed":
		return thrift.NewTFramedTransportFactoryConf(thrift.NewTTransportFactory(), conf), conf
	case "buffered zlib":
		return thrift.NewTZlibTransportFactoryWithFactory(-1, thrift.NewTTransportFactory()), conf
	case "framed zlib":
		return thrift.NewTZlibTransportFactoryWithFactory(-1, thrift.NewTFramedTransportFactoryConf(thrift.NewTTransportFactory(), conf)), conf
	case "header zlib":
		conf.THeaderTransforms = []thrift.THeaderTransformID{thrift.TransformZlib}
	}
	return thrift.NewTBufferedTransportFactory(8192), conf
}

func protocols(name, transport string, conf *thrift.TConfiguration) thrift.TProtocolFactory {
	if transport == "header" || transport == "header zlib" {
		id := thrift.THeaderProtocolBinary
		if name == "compact" {
			id = thrift.THeaderProtocolCompact
		}
		conf.THeaderProtocolID = &id
		return thrift.NewTHeaderProtocolFactoryConf(conf)
	}
	return factories[name]
}

type shopHandler struct{}

func (shopHandler) Ping(_ context.Context, word string) (string, error) { return word, nil }

func (shopHandler) GetOrder(ctx context.Context, id shop.OrderId) (*shop.Order, error) {
	switch thrift.Tuuid(id).String()[0] {
	case '0':
		return nil, &shop.NotFound{ID: "nothing"}
	case '1':
		return nil, &shared.Closed{Message: "it's night", OpensAt: 7}
	case '2':
		return nil, fmt.Errorf("the oven is broken")
	}
	if city, ok := thrift.GetHeader(ctx, "city"); ok {
		o := order()
		o.City = city
		return o, nil
	}
	return order(), nil
}

func (shopHandler) SaveOrder(_ context.Context, o *shop.Order, again bool) error {
	if !again {
		return &shop.SoldOut{Item: o.City, Left: 2}
	}
	return nil
}

func (shopHandler) Count(context.Context) (int32, error) { return visits, nil }

var visits int32

func (shopHandler) Visit(context.Context, string) error { visits++; return nil }

func (shopHandler) Many(_ context.Context, a int8, b int16, c int32, d int64, e string, f bool, g float64, h shop.Status) ([]shop.Status, error) {
	if a == -1 && b == -2 && c == -3 && d == -4 && e == "five" && f && g == 6.5 {
		return []shop.Status{h, shop.Status(99)}, nil
	}
	return nil, nil
}

func (shopHandler) Type(_ context.Context, match, w string) (string, error) { return match + w, nil }

func serve(port, protocol, transport string) {
	socket, err := thrift.NewTServerSocket("127.0.0.1:" + port)
	must(err)
	t, conf := transports(transport)
	p := protocols(protocol, transport, conf)
	var processor thrift.TProcessor = shop.NewShopProcessor(shopHandler{})
	if len(os.Args) > 5 {
		many := thrift.NewTMultiplexedProcessor()
		many.RegisterProcessor("Shop", processor)
		processor = many
	}
	fmt.Println("ready")
	must(thrift.NewTSimpleServer4(processor, socket, t, p).Serve())
}

func call(port, protocol, transport string) {
	t, conf := transports(transport)
	p := protocols(protocol, transport, conf)
	wire, err := t.GetTransport(thrift.NewTSocketConf("127.0.0.1:"+port, conf))
	must(err)
	must(wire.Open())
	in, out := p.GetProtocol(wire), p.GetProtocol(wire)
	if len(os.Args) > 5 {
		out = thrift.NewTMultiplexedProtocol(out, "Shop")
	}
	client := shop.NewShopClient(thrift.NewTStandardClient(in, out))
	ctx := context.Background()

	word, err := client.Ping(ctx, "héllo")
	must(err)
	check(word == "héllo", "ping")

	if transport == "header" {
		ctx = thrift.SetWriteHeaderList(thrift.SetHeader(ctx, "city", "Laval"), []string{"city"})
	}
	o, err := client.GetOrder(ctx, shop.OrderId(id(orderID)))
	must(err)
	want := order()
	if transport == "header" {
		want.City = "Laval"
	}
	// Keys that are pointers are never equal: look at them apart.
	check(len(o.Change) == 1, "change")
	o.Change = want.Change
	check(o.Equals(want), "getOrder")

	_, err = client.GetOrder(ctx, shop.OrderId(id("00000000-0000-0000-0000-000000000000")))
	missing, ok := err.(*shop.NotFound)
	check(ok && missing.ID == "nothing", "NotFound")
	_, err = client.GetOrder(ctx, shop.OrderId(id("10000000-0000-0000-0000-000000000000")))
	closed, ok := err.(*shared.Closed)
	check(ok && closed.OpensAt == 7, "Closed")
	_, err = client.GetOrder(ctx, shop.OrderId(id("20000000-0000-0000-0000-000000000000")))
	broken, ok := err.(thrift.TApplicationException)
	check(ok && broken.TypeId() == thrift.INTERNAL_ERROR, "an internal error")

	must(client.SaveOrder(ctx, order(), true))
	sold, ok := client.SaveOrder(ctx, order(), false).(*shop.SoldOut)
	check(ok && sold.Left == 2 && sold.Item == "Montreal", "SoldOut")

	must(client.Visit(ctx, "/"))
	must(client.Visit(ctx, "/menu"))
	n, err := client.Count(ctx)
	must(err)
	check(n == 2, "count")
	states, err := client.Many(ctx, -1, -2, -3, -4, "five", true, 6.5, shop.Status_STATUS_LATE)
	must(err)
	check(len(states) == 2 && states[0] == shop.Status_STATUS_LATE && states[1] == 99, "many")
	text, err := client.Type(ctx, "a", "b")
	must(err)
	check(text == "ab", "type")
	fmt.Println("ok")
}

func check(good bool, what string) {
	if !good {
		fmt.Println("FAILED:", what)
		os.Exit(1)
	}
}

func main() {
	switch os.Args[1] {
	case "golden":
		golden()
	case "serve":
		serve(os.Args[2], os.Args[3], os.Args[4])
	case "call":
		call(os.Args[2], os.Args[3], os.Args[4])
	}
}
