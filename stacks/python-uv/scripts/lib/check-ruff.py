"""Run ruff for the check of the Stack and print each finding with the rule ID first.

Usage: python -I check-ruff.py <ruff> <configuration file> <table of the rule IDs>

The operation check (../check.sh) calls this script in the repository of the service, with the
interpreter of the environment of the check tool. It reads the table of the rule IDs
(../../checks/rule-ids.txt), runs ruff on the sources in the working folder with the
configuration of the Stack only, and reads the JSON report of ruff. Each finding is one line:
the rule ID, two spaces, the place (path:row:column), the reason with the code of ruff. First it
asks ruff for the list of the sources: a run with no source is not a pass.

Exit status: 0 no finding; 1 a finding of a code of the table; 3 could not run: the table is not
valid, ruff ended abnormally, its report cannot be read, ruff found no Python source, or ruff
reported a code that the table does not map (for example a file that ruff cannot parse) and no
finding of the table.
"""

import json
import os
import re
import subprocess
import sys

CODE = re.compile(r"^[A-Z]+[0-9]+$")
RULE_ID = re.compile(r"^[A-Z]+-[0-9]+$")


def could_not_run(reason):
    print(reason)
    sys.exit(3)


def read_table(path):
    """Return {code: rule ID} from the table; stop with exit 3 when it is not valid."""
    table = {}
    try:
        with open(path, encoding="utf-8") as handle:
            lines = handle.read().splitlines()
    except OSError as error:
        could_not_run(f"cannot read the table of the rule IDs {path}: {error}")
    for number, line in enumerate(lines, start=1):
        fields = line.split()
        if not fields or fields[0].startswith("#"):
            continue
        if len(fields) != 2 or not CODE.match(fields[0]) or not RULE_ID.match(fields[1]):
            could_not_run(f"{path}:{number}: want '<code> <rule ID>', got '{line}'")
        if fields[0] in table:
            could_not_run(f"{path}:{number}: the code {fields[0]} maps to more than one rule ID")
        table[fields[0]] = fields[1]
    if not table:
        could_not_run(f"the table of the rule IDs {path} has no line")
    return table


def place(finding, root):
    filename = finding.get("filename") or "?"
    path = os.path.relpath(os.path.realpath(filename), root)
    location = finding.get("location") or {}
    if location.get("row") is None:
        return path
    return f"{path}:{location['row']}:{location.get('column', 0)}"


def run_ruff(command):
    """Run ruff check on the working folder; return its standard output."""
    try:
        run = subprocess.run(command, stdout=subprocess.PIPE, text=True)
    except OSError as error:
        could_not_run(f"cannot run {command[0]}: {error}")
    if run.returncode not in (0, 1):
        could_not_run(f"ruff ended abnormally: exit {run.returncode} (see the lines of ruff above)")
    return run.stdout


def main(argv):
    if len(argv) != 4:
        could_not_run("usage: check-ruff.py <ruff> <configuration file> <table of the rule IDs>")
    ruff, config, table_path = argv[1:]
    table = read_table(table_path)
    root = os.path.realpath(os.getcwd())
    base = [ruff, "check", ".", "--config", config, "--no-cache"]

    # ruff passes (exit 0) when it finds no source. check does not: nothing to check.
    if not run_ruff(base + ["--show-files"]).strip():
        could_not_run(f"no Python source in {root}: ruff found no *.py or *.pyi file outside "
                      "the folders that checks/ruff.toml excludes; nothing to check")

    report = run_ruff(base + [
        "--select", ",".join(table),
        "--ignore-noqa",
        "--output-format", "json",
    ])
    try:
        findings = json.loads(report or "[]")
    except ValueError as error:
        could_not_run(f"cannot read the report of ruff: {error}")

    mapped, unmapped = [], []
    for finding in findings:
        code = finding.get("code")
        line = f"{place(finding, root)}: {finding.get('message', '')} ({code})"
        if code in table:
            mapped.append(f"{table[code]}  {line}")
        else:
            unmapped.append(line)
    for line in mapped:
        print(line)
    for line in unmapped:
        print(f"no rule ID for this finding (the code is not in the table): {line}")
    print(f"ruff: {len(mapped)} finding(s) of the rules"
          + (f", {len(unmapped)} finding(s) with no rule ID" if unmapped else ""))
    if mapped:
        return 1
    if unmapped:
        return 3
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
