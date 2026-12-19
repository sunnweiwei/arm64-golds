"""--help/--version of arm64 ProgramLab task images, run natively (as compare.py runs them under qemu on sa).
usage: probe.py TASKS.json CHUNK NCHUNKS OUT.jsonl"""
import json
import subprocess
import sys

PROBE = ('cd /tmp; for a in --help --version; do echo "## $a"; timeout 20 /workspace/executable $a </dev/null 2>&1 | head -c 20000;'
         ' echo "## rc=$?"; done')
ENV = ["-e", "HOME=/tmp", "-e", "NO_COLOR=1", "-e", "TERM=dumb", "-e", "COLUMNS=100", "-e", "LANG=C.UTF-8"]
rows = json.load(open(sys.argv[1]))[int(sys.argv[2])::int(sys.argv[3])]
with open(sys.argv[4], "w") as out:
    for row in rows:
        subprocess.run(["docker", "pull", "-q", row["ref"]], capture_output=True)
        try:
            done = subprocess.run(["docker", "run", "--rm", "--network", "none", "--user", "1000:1000", *ENV,
                                   "--entrypoint", "", row["ref"], "sh", "-c", PROBE],
                                  capture_output=True, text=True, errors="replace", timeout=600)
            arm = done.stdout + done.stderr
        except subprocess.TimeoutExpired:
            arm = "TIMEOUT"
        subprocess.run(["docker", "rmi", "-f", row["ref"]], capture_output=True)
        out.write(json.dumps(dict(task=row["task"], arm=arm[-3000:])) + "\n")
        out.flush()
        print(row["task"], len(arm), flush=True)
