"""Integration checks for the Issue 1 network topology."""

import socket
import urllib.request

SERVER = "server"
OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}))

with OPENER.open(f"http://{SERVER}/", timeout=5) as response:
    assert response.status == 200

try:
    with socket.create_connection(("1.1.1.1", 80), timeout=3):
        raise AssertionError("The isolated network can reach the internet")
except (TimeoutError, OSError):
    pass

print("OK: client reached server and isolated networks blocked external access")
