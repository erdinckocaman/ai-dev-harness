"""Read the XML report (JUnit) of pytest for the operation test of the Stack.

Usage: python -I -B junit-report.py <report>

The operation test (../test.sh) runs this script with the interpreter of TOOLCHAIN, with -I, so
that no file of the repository of the service is imported. It prints one line for each test
module or class (tests, failures, errors, skipped), one line for each failed or erred test, and
last the totals: "totals <tests> <failures> <errors> <skipped>". A report that cannot be read
ends the script with an exit status that is not 0.
"""

import sys
import xml.etree.ElementTree as ET

root = ET.parse(sys.argv[1]).getroot()
suites = [root] if root.tag == "testsuite" else root.findall("testsuite")
totals = [0, 0, 0, 0]
rows = {}
failed = []
for suite in suites:
    for i, key in enumerate(("tests", "failures", "errors", "skipped")):
        totals[i] += int(suite.get(key, "0"))
    for case in suite.iter("testcase"):
        group = case.get("classname") or case.get("name", "")
        row = rows.setdefault(group, [0, 0, 0, 0])
        row[0] += 1
        name = case.get("name", "")
        place = group + "::" + name if case.get("classname") else group
        if case.find("failure") is not None:
            row[1] += 1
            failed.append("  FAILED " + place)
        if case.find("error") is not None:
            row[2] += 1
            failed.append("  ERROR  " + place)
        if case.find("skipped") is not None:
            row[3] += 1
print("%-7s %-6s %-6s %-7s %s" % ("TESTS", "FAIL", "ERROR", "SKIPPED", "MODULE"))
for group, row in rows.items():
    print("%-7d %-6d %-6d %-7d %s" % (row[0], row[1], row[2], row[3], group))
for line in failed:
    print(line)
print("totals %d %d %d %d" % tuple(totals))
