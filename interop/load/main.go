// Command load puts a server under load and checks every answer. It calls the
// echo service of GRPCInteropServer, in two parts:
//
//  1. Many calls at once for a while. Prints the calls per second and how long
//     they took. A second round makes one call at a time, for the time of a
//     small call.
//  2. Many connections, each cut at a random moment of a call. A few other
//     clients go on calling, for the server must not make them pay for it.
//
// It fails on a wrong answer, on an error that no cut explains, and when the
// server still has a connection or a call afterwards.
package main

import (
	"bytes"
	"context"
	"errors"
	"flag"
	"fmt"
	"io"
	"log"
	"math/rand/v2"
	"net"
	"net/http"
	"os"
	"slices"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"google.golang.org/grpc"
	"google.golang.org/grpc/credentials/insecure"
	"google.golang.org/grpc/mem"
)

const (
	service   = "/grpcpharo.interop.Echo/"
	cutWithin = 500 * time.Millisecond
)

// bytesCodec sends and receives the bytes as they are.
type bytesCodec struct{}

func (bytesCodec) Marshal(v any) (mem.BufferSlice, error) {
	return mem.BufferSlice{mem.SliceBuffer(*v.(*[]byte))}, nil
}
func (bytesCodec) Unmarshal(data mem.BufferSlice, v any) error {
	*v.(*[]byte) = data.Materialize()
	return nil
}
func (bytesCodec) Name() string { return "proto" }

func connect(address string, options ...grpc.DialOption) *grpc.ClientConn {
	options = append(options,
		grpc.WithTransportCredentials(insecure.NewCredentials()),
		grpc.WithDefaultCallOptions(grpc.ForceCodecV2(bytesCodec{})))
	conn, err := grpc.NewClient("passthrough:///"+address, options...)
	if err != nil {
		log.Fatal(err)
	}
	return conn
}

func randomMessage(size int) []byte {
	message := make([]byte, size)
	for i := range message {
		message[i] = byte(rand.Uint32())
	}
	return message
}

var wrong, failed atomic.Int64

func report(counter *atomic.Int64, format string, args ...any) {
	if counter.Add(1) <= 10 {
		log.Printf(format, args...)
	}
}

// say makes one call and checks its answer.
func say(ctx context.Context, conn *grpc.ClientConn, message []byte) error {
	var answer []byte
	if err := conn.Invoke(ctx, service+"Say", &message, &answer); err != nil {
		return err
	}
	if !bytes.Equal(answer, message) {
		report(&wrong, "Say: %d bytes came back wrong", len(message))
	}
	return nil
}

// steady calls from many goroutines, which share a few connections.
func steady(address string, calls, connections, size int, duration time.Duration) {
	conns := make([]*grpc.ClientConn, connections)
	for i := range conns {
		conns[i] = connect(address)
		defer conns[i].Close()
	}
	times := make([][]time.Duration, calls)
	var all sync.WaitGroup
	start := time.Now()
	for i := range calls {
		all.Go(func() {
			for time.Since(start) < duration {
				before := time.Now()
				if err := say(context.Background(), conns[i%connections], randomMessage(size)); err != nil {
					report(&failed, "Say: %v", err)
					continue
				}
				times[i] = append(times[i], time.Since(before))
			}
		})
	}
	all.Wait()
	took := time.Since(start)
	sorted := slices.Concat(times...)
	slices.Sort(sorted)
	at := func(share float64) time.Duration {
		return sorted[int(share*float64(len(sorted)-1))].Round(10 * time.Microsecond)
	}
	fmt.Printf("%d at once on %d connections, %d bytes: %d calls, %.0f per second, half within %v, 99%% within %v\n",
		calls, connections, size, len(sorted), float64(len(sorted))/took.Seconds(), at(0.5), at(0.99))
}

// cutOne makes calls on a connection of its own, and closes the connection
// under them. Half of the time the system then resets it, instead of ending it.
func cutOne(address string) {
	raw, err := net.Dial("tcp", address)
	if err != nil {
		report(&failed, "The server took no connection: %v", err)
		return
	}
	var isCut atomic.Bool
	if rand.IntN(2) == 0 {
		raw.(*net.TCPConn).SetLinger(0)
	}
	timer := time.AfterFunc(rand.N(cutWithin), func() {
		isCut.Store(true)
		raw.Close()
	})
	defer timer.Stop()
	var once sync.Once
	conn := connect(address, grpc.WithContextDialer(func(context.Context, string) (net.Conn, error) {
		var dialled net.Conn
		once.Do(func() { dialled = raw })
		if dialled == nil {
			return nil, errors.New("it was cut")
		}
		return dialled, nil
	}))
	defer conn.Close()
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()

	method := []string{"Say", "Talk", "Repeat"}[rand.IntN(3)]
	err = callUntilCut(ctx, conn, method, randomMessage(rand.IntN(50000)))
	if !isCut.Load() || ctx.Err() != nil {
		report(&failed, "%s: ended, but not with its connection: %v", method, err)
	}
}

func callUntilCut(ctx context.Context, conn *grpc.ClientConn, method string, message []byte) error {
	if method == "Say" {
		for {
			if err := say(ctx, conn, message); err != nil {
				return err
			}
		}
	}
	stream, err := conn.NewStream(ctx, &grpc.StreamDesc{ServerStreams: true, ClientStreams: true}, service+method)
	if err != nil {
		return err
	}
	for first := true; ; first = false {
		if first || method == "Talk" {
			// The error of a send is only that there is one. Receiving says which.
			stream.SendMsg(&message)
		}
		if first && method == "Repeat" {
			stream.CloseSend()
		}
		var answer []byte
		if err := stream.RecvMsg(&answer); err != nil {
			return err
		}
		if !bytes.Equal(answer, message) {
			report(&wrong, "%s: %d bytes came back wrong", method, len(message))
		}
	}
}

func cut(address string, connections, atOnce int) {
	var others, cuts sync.WaitGroup
	done := make(chan struct{})
	var good atomic.Int64
	for range 5 {
		others.Go(func() {
			conn := connect(address)
			defer conn.Close()
			for {
				select {
				case <-done:
					return
				default:
				}
				ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
				if err := say(ctx, conn, randomMessage(100)); err != nil {
					report(&failed, "A client that was not cut: %v", err)
				}
				cancel()
				good.Add(1)
			}
		})
	}
	start := time.Now()
	var next atomic.Int64
	for range atOnce {
		cuts.Go(func() {
			for next.Add(1) <= int64(connections) {
				cutOne(address)
			}
		})
	}
	cuts.Wait()
	close(done)
	others.Wait()
	fmt.Printf("%d connections cut, %d at once, in %v, while 5 other clients made %d calls\n",
		connections, atOnce, time.Since(start).Round(time.Second), good.Load())
}

func ask(url string) string {
	response, err := http.Get(url)
	if err != nil {
		log.Fatal(err)
	}
	defer response.Body.Close()
	body, _ := io.ReadAll(response.Body)
	return string(body)
}

func main() {
	address := flag.String("address", "", "where the server listens")
	driver := flag.String("driver", "", "the URL that tells what the server has left")
	duration := flag.Duration("for", time.Minute, "how long the calls go on")
	calls := flag.Int("calls", 100, "how many calls at once")
	cuts := flag.Int("cuts", 10000, "how many connections to cut")
	flag.Parse()

	idle := ask(*driver + "/left")
	steady(*address, 1, 1, 100, *duration/6)
	steady(*address, *calls, 1, 100, *duration)
	steady(*address, *calls, 20, 100, *duration/6)
	if *cuts > 0 {
		cut(*address, *cuts, 100)
	}

	// A connection that was cut is gone as soon as the server reads its end.
	var left string
	for range 50 {
		if left = ask(*driver + "/left"); left == idle {
			break
		}
		time.Sleep(100 * time.Millisecond)
	}
	fmt.Printf("Wrong answers: %d. Failed calls: %d\n", wrong.Load(), failed.Load())
	fmt.Printf("Left before: %s. Left after: %s\n", idle, left)
	if wrong.Load() > 0 || failed.Load() > 0 || left != idle || !strings.HasPrefix(left, "0 connections, 0 calls") {
		os.Exit(1)
	}
}
