// Command health runs the health service of grpc-go for the interoperability
// tests, and lets them drive it: a test sets a status, watches it change, and
// asks how the server saw the watch end.
//
// It listens on two ports of the loopback interface and prints them. They are
// free ones, unless -port and -control-port name them. The first takes gRPC
// calls. The second takes plain HTTP requests:
//
//	/set?service=NAME&status=SERVING   sets a status
//	/ended?service=NAME                waits for one watch of the service to
//	                                   end, and answers why
package main

import (
	"flag"
	"fmt"
	"log"
	"net"
	"net/http"
	"sync"
	"time"

	"google.golang.org/grpc"
	"google.golang.org/grpc/health"
	healthpb "google.golang.org/grpc/health/grpc_health_v1"
)

// watches keeps how each watch ended, by the name of its service.
type watches struct {
	mu    sync.Mutex
	ended map[string]chan string
}

func (w *watches) of(service string) chan string {
	w.mu.Lock()
	defer w.mu.Unlock()
	if w.ended == nil {
		w.ended = map[string]chan string{}
	}
	if w.ended[service] == nil {
		w.ended[service] = make(chan string, 1000)
	}
	return w.ended[service]
}

// namedStream remembers the service that the client asks to watch.
type namedStream struct {
	grpc.ServerStream
	service string
}

func (s *namedStream) RecvMsg(m any) error {
	err := s.ServerStream.RecvMsg(m)
	if request, ok := m.(*healthpb.HealthCheckRequest); ok && err == nil {
		s.service = request.Service
	}
	return err
}

// intercept notes the state of the call when the health service is done with it.
func (w *watches) intercept(srv any, stream grpc.ServerStream, _ *grpc.StreamServerInfo, handler grpc.StreamHandler) error {
	named := &namedStream{ServerStream: stream}
	err := handler(srv, named)
	w.of(named.service) <- fmt.Sprint(stream.Context().Err())
	return err
}

func listen(port int) net.Listener {
	listener, err := net.Listen("tcp", fmt.Sprintf("127.0.0.1:%d", port))
	if err != nil {
		log.Fatal(err)
	}
	return listener
}

func main() {
	port := flag.Int("port", 0, "the port for gRPC calls, 0 for a free one")
	controlPort := flag.Int("control-port", 0, "the port for HTTP requests, 0 for a free one")
	flag.Parse()

	statuses := health.NewServer()
	seen := &watches{}
	server := grpc.NewServer(grpc.StreamInterceptor(seen.intercept))
	healthpb.RegisterHealthServer(server, statuses)

	http.HandleFunc("/set", func(w http.ResponseWriter, r *http.Request) {
		status, known := healthpb.HealthCheckResponse_ServingStatus_value[r.FormValue("status")]
		if !known {
			http.Error(w, "unknown status", http.StatusBadRequest)
			return
		}
		statuses.SetServingStatus(r.FormValue("service"), healthpb.HealthCheckResponse_ServingStatus(status))
		fmt.Fprint(w, "set")
	})
	http.HandleFunc("/ended", func(w http.ResponseWriter, r *http.Request) {
		select {
		case reason := <-seen.of(r.FormValue("service")):
			fmt.Fprint(w, reason)
		case <-time.After(2 * time.Second):
			http.Error(w, "the watch goes on", http.StatusGatewayTimeout)
		}
	})

	calls, control := listen(*port), listen(*controlPort)
	fmt.Printf("listening on %d, driven on %d\n", calls.Addr().(*net.TCPAddr).Port, control.Addr().(*net.TCPAddr).Port)
	go func() { log.Fatal(http.Serve(control, nil)) }()
	log.Fatal(server.Serve(calls))
}
