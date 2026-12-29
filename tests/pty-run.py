#!/usr/bin/env python3
"""Run a command on a pseudo-terminal and answer its prompts.

pty-run.py EXPECT SEND [EXPECT SEND ...] -- CMD [ARG ...]

Waits for each EXPECT text in turn, then types SEND (\\n is Enter). Prints the
command's output and exits with its status, or 124 if a prompt never comes.
"""
import os
import pty
import select
import sys
import time

split = sys.argv.index("--")
steps = [
    (sys.argv[i].encode(), sys.argv[i + 1].replace("\\n", "\n").encode())
    for i in range(1, split, 2)
]
pid, fd = pty.fork()
if pid == 0:
    os.execvp(sys.argv[split + 1], sys.argv[split + 1 :])
out, seen, deadline = b"", 0, time.time() + 60
while time.time() < deadline:
    if steps and steps[0][0] in out[seen:]:
        seen = len(out)
        time.sleep(0.3)  # a person answers after the prompt, not with it
        try:
            os.write(fd, steps[0][1])
        except OSError:  # it ended without waiting for the answer
            break
        steps.pop(0)
    if not select.select([fd], [], [], 0.2)[0]:
        continue
    try:
        data = os.read(fd, 4096)
    except OSError:  # Linux: the command closed the terminal
        break
    if not data:
        break
    out += data
else:
    os.kill(pid, 9)
sys.stdout.write(out.decode(errors="replace").replace("\r\n", "\n"))
sys.stdout.flush()
status = os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1])
sys.exit(124 if steps or status < 0 else status)
