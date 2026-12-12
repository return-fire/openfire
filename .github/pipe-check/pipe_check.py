"""Stands in for Recomp Launcher on Windows: a byte-mode named pipe, as the launcher makes it, starting Godot on
check.gd with RL_SESSION naming the pipe, and checks what arrives: hello first, the medal from before marked earlier,
then the medal won live.

Run twice: with one instance waiting, as the launcher keeps it (a new one is made once a client connects), and with
two. Godot's FileAccess.open looks at the path (GetFileAttributesW) before opening it, which on a pipe connects and
leaves at once, using up a waiting instance.

  python .github/pipe-check/pipe_check.py <Godot console exe>
"""
import _winapi, json, os, subprocess, sys, threading, time

exe = sys.argv[1]
here = os.path.dirname(os.path.abspath(__file__))


def run(waiting: int) -> bool:
    name = r"\\.\pipe\openfire-check-%d-%d" % (os.getpid(), waiting)
    conns = []

    def instance():
        h = _winapi.CreateNamedPipe(name, _winapi.PIPE_ACCESS_DUPLEX, 0, _winapi.PIPE_UNLIMITED_INSTANCES,
                                    65536, 65536, 0, _winapi.NULL)  # 0: byte type, byte read mode, waiting
        try:
            _winapi.ConnectNamedPipe(h, False)
        except OSError as e:
            if e.winerror != _winapi.ERROR_PIPE_CONNECTED:
                raise
        threading.Thread(target=instance, daemon=True).start()  # the next one, before this one is read
        data = b""
        try:
            _winapi.WriteFile(h, b'{"t":"quiet"}\n')
            while True:
                chunk, _ = _winapi.ReadFile(h, 4096)
                data += chunk
        except OSError:
            pass
        conns.append(data)
        _winapi.CloseHandle(h)

    for _ in range(waiting):
        threading.Thread(target=instance, daemon=True).start()
    time.sleep(0.5)
    out = subprocess.run([exe, "--headless", "--path", ".", "-s", os.path.join(here, "check.gd")],
                         env=dict(os.environ, RL_SESSION=name), capture_output=True, text=True, timeout=120)
    time.sleep(1)
    print(f"== {waiting} waiting instance(s)")
    print(out.stdout.strip())
    print(out.stderr.strip())
    print("connections:", [c.decode(errors="replace") for c in conns])
    lines = [json.loads(l) for c in conns if c for l in c.decode().splitlines() if l.strip()]
    ok = (bool(lines) and lines[0].get("t") == "hello" and lines[0].get("game") == "openfire"
          and any(m.get("name") == "first_win" and m.get("earlier") is True for m in lines)
          and any(m.get("name") == "blitz" and "earlier" not in m for m in lines)
          and "SCRIPT ERROR" not in out.stdout + out.stderr)
    print("PASS" if ok else "FAIL")
    return ok


one = run(1)
two = run(2)
print(f"one waiting (the launcher today): {'PASS' if one else 'FAIL'}, two waiting: {'PASS' if two else 'FAIL'}")
sys.exit(0 if two else 1)
