import re
import sys
from pathlib import Path

trace, nvim, host, dictionary, startup_dictionary, startup_pid_file = sys.argv[1:]
allowed = {nvim, str(Path(nvim).resolve()), host}
reads = {}
launches = set()
pending = {}
threads = {}
startup_pid = Path(startup_pid_file).read_text().strip()
startup_size = Path(startup_dictionary).stat().st_size
startup_fd = None
read_bytes = 0
handshake = False
query = False
unfinished = "<unfinished ...>"

for line in Path(trace).open():
    pid, _, call = line.partition(" ")
    call = call.strip()
    if call.endswith(unfinished):
        pending[pid] = call[:-len(unfinished)]
        continue
    if call.startswith("<... ") and " resumed>" in call:
        call = pending.pop(pid, "") + call.split(" resumed>", 1)[1]
    if call.startswith(("clone(", "clone3(")) and "CLONE_THREAD" in call:
        child = re.search(r" = (\d+)$", call)
        if child:
            threads[child[1]] = threads.get(pid, pid)
    process = threads.get(pid, pid)
    invoked = re.match(r'execve\("([^"]+)"', call)
    if invoked:
        path = invoked[1]
        assert path in allowed, line
        if path == host and "--transport=nvim" in call:
            launches.add(pid)
    assert not call.startswith("execveat("), line
    if call.startswith(("socket(", "connect(")):
        assert "AF_INET" not in call, line
    if call.startswith("openat(") and f'"{dictionary}"' in call:
        reads[process] = reads.get(process, 0) + 1
    if process != startup_pid:
        continue
    if call.startswith("openat(") and f'"{startup_dictionary}"' in call:
        opened = re.search(r" = (\d+)<", call)
        assert opened and startup_fd is None, "expected one startup dictionary descriptor"
        startup_fd = opened[1]
    if startup_fd is not None and call.startswith(f"read({startup_fd}<{startup_dictionary}>,"):
        count = re.search(r" = (\d+)$", call)
        if count:
            read_bytes += int(count[1])
    if call.startswith("write(1<pipe:") and "protocol" in call and "plugins" in call:
        assert read_bytes == startup_size, ("dictionary incomplete at handshake response", read_bytes, startup_size)
        handshake = True
    if call.startswith("read(0<pipe:") and "goda_migemo.query" in call:
        assert handshake and read_bytes == startup_size, "first conversion preceded startup dictionary read"
        query = True

assert reads and reads.keys() <= launches and all(count == 1 for count in reads.values()), reads
assert startup_pid in launches and handshake and query, "startup RPC trace incomplete"
print(f"PASS process and network trace: {len(reads)} Go processes read the local dictionary once each")
print(f"PASS startup trace: host {startup_pid} read {read_bytes} bytes before handshake and first query")
