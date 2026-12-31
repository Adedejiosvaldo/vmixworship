#!/usr/bin/env python3
"""A slow internet connection on this computer, for testing streams.

    slow_link.py LISTEN_PORT TARGET_PORT "0:8000,15:1500,60:8000"

Passes one connection after another on to TARGET_PORT. The schedule is
seconds-since-connecting:kbps for what is sent; replies aren't slowed.
"""
import socket, sys, threading, time

listen, target = int(sys.argv[1]), int(sys.argv[2])
plan = [tuple(float(x) for x in part.split(":")) for part in sys.argv[3].split(",")]


def replies(a, b):
    try:
        while data := a.recv(65536):
            b.sendall(data)
    except OSError:
        pass
    for s in (a, b):
        try:
            s.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass


server = socket.socket()
server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
server.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 32768)  # so waiting data shows up at the sender
server.bind(("127.0.0.1", listen))
server.listen()
print("ready", flush=True)
while True:
    a, _ = server.accept()
    b = socket.create_connection(("127.0.0.1", target))
    threading.Thread(target=replies, args=(b, a), daemon=True).start()
    started = due = shown = time.monotonic()
    passed = 0
    try:
        while data := a.recv(4096):
            b.sendall(data)
            now = time.monotonic()
            kbps = [rate for at, rate in plan if at <= now - started][-1]
            passed += len(data)
            if now - shown >= 2:
                print(f"link {now - started:.0f}s {passed * 8 / 1000 / (now - shown):.0f} kbps", flush=True)
                shown, passed = now, 0
            due = max(due, now - 0.05) + len(data) * 8 / (kbps * 1000)
            if due > now:
                time.sleep(due - now)
    except OSError:
        pass
    a.close()
    b.close()
