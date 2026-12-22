#!/usr/bin/env python3
"""Run the real Lime build; some upstream hxcpp/Neko versions hang after a clang failure."""
import os
import queue
import re
import signal
import subprocess
import sys
import threading
import time

def command(arch):
    if arch not in {"arm64", "x86_64"}:
        raise ValueError(f"Unknown macOS architecture: {arch}")
    return ["haxelib", "run", "lime", "build", "Project.xml", "mac",
            "-arm64" if arch == "arm64" else "-64", "-D",
            "HXCPP_ARM64" if arch == "arm64" else "HXCPP_M64", "-D", "DLC",
            "-D", "legacy_mac_ci", "-release"]
FATAL = re.compile(r"(^\s*(?:Error|Fatal error):\s|:\d+:\d+:\s+(?:fatal\s+)?error:"
                   r"|^Undefined symbols for architecture |^ld: (?:symbol\(s\) not found"
                   r"|library not found|framework not found))")

def run(command, grace=10, quiet_limit=1200):
    proc = subprocess.Popen(command, start_new_session=True, stdin=subprocess.DEVNULL,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            text=True, errors="replace", bufsize=1)
    events = queue.Queue()
    def read():
        try:
            for line in proc.stdout:
                events.put(line)
        finally:
            events.put(None)
    threading.Thread(target=read, daemon=True).start()
    began = time.monotonic()
    last, first_error, eof = began, None, False
    def stop(message):
        print(f"[legacy build] {message}", file=sys.stderr, flush=True)
        for sig in (signal.SIGTERM, signal.SIGKILL):
            try: os.killpg(proc.pid, sig)
            except ProcessLookupError: break
            try: proc.wait(timeout=3); break
            except subprocess.TimeoutExpired: pass
        return 1
    while True:
        try: event = events.get(timeout=.25)
        except queue.Empty: pass
        else:
            if event is None:
                eof = True
            else:
                print(event, end="", flush=True)
                last = time.monotonic()
                if first_error is None and FATAL.search(event):
                    first_error = last
        now = time.monotonic()
        if eof and proc.poll() is not None:
            return proc.returncode or int(first_error is not None)
        if first_error is not None and now-first_error > grace:
            return stop("Compiler reported a fatal error; ending its stalled process group.")
        if now-last > quiet_limit:
            return stop(f"No compiler output for {int(quiet_limit)} seconds; aborting the stalled job.")

if __name__ == "__main__":
    if sys.argv[1:] == ["--self-test"]:
        assert run([sys.executable, "-c", "print('watchdog normal exit')"]) == 0
        assert run([sys.executable, "-c", "import sys; sys.exit(7)"]) == 7
        assert run([sys.executable, "-c", "import time; print('Error: watchdog test', flush=True); time.sleep(20)"], grace=.2) != 0
        print("Build watchdog self-check passed.")
    else:
        sys.exit(run(command(sys.argv[1] if len(sys.argv) > 1 else "arm64")))
