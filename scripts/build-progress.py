#!/usr/bin/env python3
"""Display Swift build progress using the compiler's parseable job events."""

import json
import os
import signal
import subprocess
import sys


def main():
    sources = {argument for argument in sys.argv[1:] if argument.endswith(".swift")}
    completed = set()
    jobs = {}
    interactive = sys.stderr.isatty()
    last_line = ""
    interrupted = False

    def render(label, percent):
        nonlocal last_line
        filled = percent * 24 // 100
        bar = "#" * filled + "-" * (24 - filled)
        line = f"[{bar}] {percent:3d}%  {label}"
        if interactive:
            sys.stderr.write(f"\r\033[2K{line}")
        elif line != last_line:
            sys.stderr.write(line + "\n")
        sys.stderr.flush()
        last_line = line

    def diagnostic(message):
        if interactive:
            sys.stderr.write("\r\033[2K")
        sys.stderr.write(message)
        if not message.endswith("\n"):
            sys.stderr.write("\n")
        if interactive:
            sys.stderr.write(last_line)
        sys.stderr.flush()

    def percent_complete():
        # Reserve the final step for a successful link and compiler exit.
        return len(completed) * 100 // (len(sources) + 1)

    render(f"正在编译 Swift 源码 (0/{len(sources)})", 0)
    with subprocess.Popen(
        ["swiftc", "-parseable-output", *sys.argv[1:]],
        stderr=subprocess.PIPE,
        start_new_session=True,
    ) as process:
        def forward_signal(signum, _frame):
            nonlocal interrupted
            interrupted = True
            try:
                os.killpg(process.pid, signum)
            except ProcessLookupError:
                pass

        signal.signal(signal.SIGINT, forward_signal)
        signal.signal(signal.SIGTERM, forward_signal)

        while True:
            header = process.stderr.readline()
            if not header:
                break
            if not header.strip():
                continue
            if not header.strip().isdigit():
                diagnostic(header.decode("utf-8", errors="replace"))
                continue

            # Swift prefixes each JSON event with its UTF-8 byte count.
            payload = process.stderr.read(int(header.strip()))
            try:
                event = json.loads(payload)
            except (ValueError, UnicodeDecodeError):
                diagnostic(payload.decode("utf-8", errors="replace"))
                continue

            if event.get("output"):
                diagnostic(event["output"])

            kind = event.get("kind")
            name = event.get("name")
            if kind == "began" and name == "compile":
                jobs[event["pid"]] = sources.intersection(event.get("inputs", []))
            elif kind == "finished" and name == "compile" and event.get("exit-status") == 0:
                completed.update(jobs.pop(event["pid"], set()))
                render(
                    f"正在编译 Swift 源码 ({len(completed)}/{len(sources)})",
                    percent_complete(),
                )
            elif kind == "began" and name == "link":
                render("正在链接应用…", percent_complete())

        return_code = process.wait()

    if interrupted:
        render("编译已取消", percent_complete())
    elif return_code:
        render("编译失败，请查看上方错误信息", percent_complete())
    else:
        render("编译完成", 100)
    if interactive:
        sys.stderr.write("\n")
        sys.stderr.flush()
    return 128 - return_code if return_code < 0 else return_code


if __name__ == "__main__":
    sys.exit(main())
