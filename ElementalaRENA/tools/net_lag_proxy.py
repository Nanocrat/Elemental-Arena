"""UDP proxy that makes a localhost online match feel like the internet: delay, jitter and loss.

Usage: python tools/net_lag_proxy.py --listen 7798 --target 7791 --rtt 100 --jitter 10 --loss 2
Clients join the --listen port; the host stays on --target. --rtt is the added round trip in ms
(half each way), --jitter the largest random extra each way in ms (packets may arrive out of order),
--loss the percent dropped each way. Prints totals and stops --idle seconds after the last packet.
"""
import argparse
import heapq
import random
import select
import socket
import time

parser = argparse.ArgumentParser()
parser.add_argument("--listen", type=int, default=7798)
parser.add_argument("--target", type=int, default=7791)
parser.add_argument("--rtt", type=float, default=100.0)
parser.add_argument("--jitter", type=float, default=10.0)
parser.add_argument("--loss", type=float, default=2.0)
parser.add_argument("--seed", type=int, default=1)
parser.add_argument("--idle", type=float, default=5.0)
args = parser.parse_args()
rng = random.Random(args.seed)


def open_socket(port):
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    if hasattr(socket, "SIO_UDP_CONNRESET"):
        sock.ioctl(socket.SIO_UDP_CONNRESET, False)
    sock.bind(("127.0.0.1", port))
    sock.setblocking(False)
    return sock


front = open_socket(args.listen)
backs = {}      # client address -> socket facing the host
clients = {}    # that socket -> client address
queue = []      # (due time, order, socket to send from, destination, data)
order = passed = dropped = 0
last = time.perf_counter()
print(f"proxy {args.listen} -> {args.target}: rtt {args.rtt} ms, jitter {args.jitter} ms, loss {args.loss} %", flush=True)
while time.perf_counter() - last < (args.idle if backs else 90.0):
    wait = max(queue[0][0] - time.perf_counter(), 0.0) if queue else 0.05
    ready, _, _ = select.select([front, *clients], [], [], min(wait, 0.05))
    for sock in ready:
        while True:
            try:
                data, address = sock.recvfrom(65536)
            except (BlockingIOError, ConnectionResetError):
                break
            last = time.perf_counter()
            if sock is front:
                if address not in backs:
                    backs[address] = open_socket(0)
                    clients[backs[address]] = address
                out, to = backs[address], ("127.0.0.1", args.target)
            else:
                out, to = front, clients[sock]
            if rng.random() * 100.0 < args.loss:
                dropped += 1
                continue
            order += 1
            due = last + (args.rtt * 0.5 + rng.random() * args.jitter) / 1000.0
            heapq.heappush(queue, (due, order, out, to, data))
    while queue and queue[0][0] <= time.perf_counter():
        _, _, out, to, data = heapq.heappop(queue)
        try:
            out.sendto(data, to)
            passed += 1
        except OSError:
            pass
print(f"proxy done: {passed} passed, {dropped} dropped", flush=True)
