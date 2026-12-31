// The values that both sides write, to compare their bytes.
package main

import (
	"context"
	"encoding/hex"
	"fmt"
	"math"

	"github.com/apache/thrift/lib/go/thrift"

	"thriftcheck/gen/shop/shared"
	shop "thriftcheck/gen/shop/v1"
)

func id(text string) thrift.Tuuid { return thrift.Must(thrift.ParseTuuid(text)) }

const orderID = "550e8400-e29b-41d4-a716-446655440000"

func order() *shop.Order {
	cash, yes := int64(2000), true
	o := shop.NewOrder()
	o.ID = shop.OrderId(id(orderID))
	o.Lines = []*shop.Line{
		{Item: "latte", Cents: 525, Size: shared.Size_LARGE, Notes: []string{"no sugar", "hot"}},
		{Item: "crêpe", Cents: -1, Size: shared.Size_SMALL},
	}
	o.Status = shop.Status_STATUS_LATE
	o.Total = &shared.Money{Amount: 1437, Currency: "CAD"}
	o.Payment = &shop.Payment{Cash: &cash}
	o.Paid, o.Gift = true, &yes
	o.Weight = 2.5
	o.Photo = []byte{0, 1, 255, 128}
	o.Tags = []string{"takeaway"}
	o.Stock = map[string]int32{"latte": 40}
	o.Tiny, o.Small, o.Number = -128, 32767, math.MinInt64
	o.History = map[shop.Status]shop.Notes{shop.Status_STATUS_READY: {"on the counter"}}
	o.Change = map[*shared.Money]int32{{Amount: 5, Currency: "CAD"}: 3}
	return o
}

// Go keeps binary keys as text, and its JSON can't write every byte of one:
// without `blobs` in JSON.
func everything(blobs bool) *shop.Everything {
	swap := &shop.Line{Item: "bagel", Size: shared.Size_SMALL}
	card := "4242"
	e := shop.NewEverything()
	e.Flags = [][]bool{{true, false}, {}, {true}}
	e.Deep = map[int32]map[int64][]thrift.Tuuid{-5: {1 << 40: {id(orderID)}}}
	e.Sets = [][]int16{{1, -300}}
	e.Odd = []map[bool]float64{{true: math.Inf(1)}, {false: -0.125}}
	if blobs {
		e.Blobs = map[string][]byte{"\x00\xff": []byte("ok")}
	}
	e.Payments = []*shop.Payment{{Card: &card}, {Swap: swap}}
	e.States = []shop.Status{shop.Status_STATUS_PAID}
	e.Below = -7
	e.ByID = map[thrift.Tuuid]float64{id(orderID): 1e300}
	e.Photos = [][]byte{{}, []byte("four"), []byte("five5")}
	e.Coins = []*shared.Money{{Amount: 25, Currency: "CAD"}}
	inside := shop.NewEverything()
	long := make([]int16, 20)
	for i := range long {
		long[i] = int16(i * 100)
	}
	inside.Sets = [][]int16{long}
	e.Inside = inside
	return e
}

var factories = map[string]thrift.TProtocolFactory{
	"binary":      thrift.NewTBinaryProtocolFactoryConf(nil),
	"compact":     thrift.NewTCompactProtocolFactoryConf(nil),
	"json":        thrift.NewTJSONProtocolFactory(),
	"simple json": thrift.NewTSimpleJSONProtocolFactoryConf(nil),
}

func write(s thrift.TStruct, protocol string) string {
	buffer := thrift.NewTMemoryBuffer()
	p := factories[protocol].GetProtocol(buffer)
	if err := s.Write(context.Background(), p); err != nil {
		panic(err)
	}
	if err := p.Flush(context.Background()); err != nil {
		panic(err)
	}
	return hex.EncodeToString(buffer.Bytes())
}

// One line each: the value, the protocol, and its bytes.
func golden() {
	for _, protocol := range []string{"binary", "compact", "json", "simple json"} {
		fmt.Printf("order|%s|%s\n", protocol, write(order(), protocol))
		if protocol != "simple json" {
			fmt.Printf("everything|%s|%s\n", protocol, write(everything(protocol != "json"), protocol))
		}
	}
	for _, protocol := range []string{"binary", "compact", "json"} {
		for _, sort := range []thrift.TMessageType{thrift.CALL, thrift.ONEWAY} {
			buffer := thrift.NewTMemoryBuffer()
			p := factories[protocol].GetProtocol(buffer)
			ctx := context.Background()
			_ = p.WriteMessageBegin(ctx, "getOrder", sort, 1437)
			_ = (&shared.Money{Amount: 7, Currency: "CAD"}).Write(ctx, p)
			_ = p.WriteMessageEnd(ctx)
			_ = p.Flush(ctx)
			fmt.Printf("message %d|%s|%s\n", sort, protocol, hex.EncodeToString(buffer.Bytes()))
		}
	}
}
