"""UDP relay with delay, jitter and loss: lag_proxy.py LISTEN TARGET SECONDS"""
import heapq, random, select, socket, sys, time
listen, target, secs = map(int, sys.argv[1:4])
random.seed(5)
a = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); a.bind(("127.0.0.1", listen))
b = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); b.connect(("127.0.0.1", target))
guest, q, n, end = None, [], 0, time.time() + secs
while time.time() < end:
    for s in select.select([a, b], [], [], 0.002)[0]:
        try:
            if s is a: data, guest = a.recvfrom(65535)
            else: data = b.recv(65535)
        except OSError: continue
        if random.random() < 0.03: continue
        n += 1; heapq.heappush(q, (time.time() + random.uniform(0.03, 0.06), n, s is a, data))
    while q and q[0][0] <= time.time():
        _, _, up, data = heapq.heappop(q)
        try:
            b.send(data) if up else a.sendto(data, guest)
        except OSError: pass
