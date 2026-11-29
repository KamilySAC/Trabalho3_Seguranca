"""Integration checks for the network topology and plaintext HTTP form."""

import socket
import urllib.parse
import urllib.request

SERVER = "server"
OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}))

with OPENER.open(f"http://{SERVER}/", timeout=5) as response:
    assert response.status == 200
    page = response.read().decode()
    assert '<form action="/login" method="post">' in page

payload = urllib.parse.urlencode(
    {"username": "aluno", "password": "senha123"}
).encode()
request = urllib.request.Request(
    f"http://{SERVER}/login",
    data=payload,
    headers={"Content-Type": "application/x-www-form-urlencoded"},
)
with OPENER.open(request, timeout=5) as response:
    assert response.status == 200
    assert "received" in response.read().decode()

try:
    with socket.create_connection(("1.1.1.1", 80), timeout=3):
        raise AssertionError("The isolated network can reach the internet")
except (TimeoutError, OSError):
    pass

print("OK: HTTP GET/POST reached server and isolated networks blocked external access")
