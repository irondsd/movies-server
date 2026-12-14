"""Exercise the app with temporary shares, isolated settings, and a loopback listener."""
import concurrent.futures
import contextlib
import http.client
import pathlib
import socket
import subprocess
import sys
import tempfile
import time


@contextlib.contextmanager
def launch(*folders):
    global port, process
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    process = subprocess.Popen(["build/probe", str(port), *folders], stdin=subprocess.PIPE,
                               stdout=subprocess.PIPE, text=True)
    try:
        wait_for("Server Running")
        yield
    finally:
        if process.poll() is None:
            process.communicate("quit\n", timeout=5)
        assert process.returncode == 0


def command(line="menu"):
    process.stdin.write(line + "\n")
    process.stdin.flush()
    result = process.stdout.readline().strip()
    assert result, "App stopped unexpectedly"
    return result


def wait_for(label, timeout=5):
    deadline = time.monotonic() + timeout
    while True:
        menu = command()
        if label in menu:
            return menu
        assert time.monotonic() < deadline, menu
        time.sleep(0.1)


def check_hold(wanted):
    assertions = subprocess.check_output(["pmset", "-g", "assertions"], text=True)
    ours = [line for line in assertions.splitlines() if f"pid {process.pid}(" in line
            and "Movies Server streaming video" in line]
    assert bool(ours) == wanted, ours
    if ours:
        assert "PreventUserIdleSystemSleep" in ours[0]
        print(ours[0].strip())


def request(path, status=200, method="GET", **headers):
    with contextlib.closing(http.client.HTTPConnection("127.0.0.1", port, timeout=4)) as client:
        client.request(method, path, headers=headers)
        response = client.getresponse()
        assert response.status == status, (path, response.status)
        return response.read(), response.headers


with tempfile.TemporaryDirectory() as temp:
    root = pathlib.Path(temp)
    movies = root / "Movies"
    other = root / "Other Films"
    movies.mkdir()
    other.mkdir()
    (movies / "Series").mkdir()
    video = bytes(range(256)) * 8192
    (movies / "Test.mkv").write_bytes(video)
    (movies / "Test.srt").write_bytes(video)
    (movies / ".private").write_bytes(video)
    (movies / "Series" / "A & B #1.mp4").write_bytes(video)
    (movies / "linked").symlink_to(other)
    (movies / "file-link").symlink_to(movies / "Test.mkv")
    (other / "test.txt").write_text("other")
    with launch(movies):
        assert request("/healthz")[0] == b"ok\n"
        listing = request("/")[0]
        assert b"Test.mkv" in listing and b"linked" not in listing and b".private" not in listing
        assert request("/Series", 301)[1]["Location"] == "/Series/"
        assert b"A%20%26%20B%20%231.mp4" in request("/Series/")[0]
        assert request("/Series/A%20%26%20B%20%231.mp4", method="HEAD")[0] == b""
        for path in ["/.private", "/%2eprivate", "/%2e%2e/Other%20Films/test.txt", "/file-link",
                     "/linked/test.txt", "/Series%2f..%2fTest.mkv", "/Test.mkv%00/foo"]:
            request(path, 404)
        request("/Test.mkv", 405, "PUT")
        assert request("/Test.srt")[0] == video
        assert request("/Test.mkv", method="HEAD")[1]["Content-Length"] == str(len(video))
        assert request("/Test.mkv", 206, Range="bytes=-100")[0] == video[-100:]
        assert request("/Test.mkv", 206, Range="bytes=2097150-")[0] == video[-2:]
        assert request("/Test.mkv", 416, Range="bytes=2097152-")[1]["Content-Range"] == f"bytes */{len(video)}"
        check_hold(False)
        print("Listings, read-only paths, metadata, subtitles and range handling passed")
        body, headers = request("/Test.mkv", 206, Range="bytes=1024-1049599")
        assert headers["Content-Range"] == f"bytes 1024-1049599/{len(video)}"
        assert body == video[1024:1049600]
        print(wait_for("Keeping Mac awake"))
        check_hold(True)
        assert "Sleep prevention off" in command("off")
        check_hold(False)
        assert "Keeping Mac awake" in command("on")
        check_hold(True)
        command("1")
        if "--wait" in sys.argv:
            print("Checking one-minute expiry in real time")
            wait_for("Normal sleep", 66)
            check_hold(False)
        with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
            assert all(result[0] == video for result in pool.map(request, ["/Test.mkv"] * 8))
        wait_for("Keeping Mac awake")
        assert "Server Stopped" in command("stop")
        check_hold(False)
        command("start")
        wait_for("Server Running")
        assert request("/healthz")[0] == b"ok\n"
        print("Power, preference changes, concurrent transfers and restart passed")
    with launch(movies, other):
        assert b"Other%20Films/" in request("/")[0]
        assert request("/Other%20Films/test.txt")[0] == b"other"
        assert request("/Movies/Test.mkv")[0] == video
        request("/Test.mkv", 404)
        print("Multiple folders passed")
