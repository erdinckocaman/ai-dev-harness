"""The files of the operation version of the Stack: pyproject.toml and uv.lock.

The script scripts/version.sh runs this file with the interpreter of TOOLCHAIN, in the source
repository:

    python -I -B version.py read [<package name>]
    python -I -B version.py set <version> <package name>

It reads the files with tomllib. It writes a file as text: it replaces only the value of one
version line, so each other line of the file stays as it is. It writes the new text back into the
same file, so the file keeps its mode.

On exit status 0 the output is the result: the version (read), or the changed files (set). On
another status, the last line of the output is the reason, and scripts/version.sh makes it the
result line: 1 a write or the self-check failed, 2 a wrong argument, 3 could not run (then no
file is changed).
"""

import copy
import re
import sys
import tomllib

PYPROJECT = "pyproject.toml"
LOCK = "uv.lock"

# The characters of a version that set takes. The entry point gives set a strict version only;
# this check keeps a quote or a line end out of a TOML string.
VERSION_WORD = re.compile(r"[0-9A-Za-z.+!-]+")
# A table header, and an array of tables header: [name] or [[name]], with an optional comment.
TABLE = re.compile(r"\s*\[\s*([^\[\]]+?)\s*\]\s*(#.*)?")
ARRAY_TABLE = re.compile(r"\s*\[\[\s*([^\[\]]+?)\s*\]\]\s*(#.*)?")
# A version line: version = "<value>", with an optional comment. The groups keep each part of
# the line that is not the value.
VERSION_LINE = re.compile(r"(\s*version\s*=\s*)([\"'])([^\"']*)(\2.*)", re.DOTALL)


class Stop(Exception):
    """Ends the run with an exit status and a reason."""

    def __init__(self, status: int, reason: str) -> None:
        super().__init__(reason)
        self.status = status
        self.reason = reason


def load_text(path: str) -> str:
    """Returns the text of a file, with its line ends as they are."""
    try:
        with open(path, encoding="utf-8", newline="") as file:
            return file.read()
    except OSError as error:
        raise Stop(3, f"cannot read {path}: {error.strerror}") from None


def parse(path: str, text: str) -> dict:
    """Returns the TOML document of a text."""
    try:
        return tomllib.loads(text)
    except tomllib.TOMLDecodeError as error:
        raise Stop(3, f"{path} is not valid TOML: {error}") from None


def static_version(document: dict) -> str:
    """Returns version of the table [project], or stops when it is not static."""
    project = document.get("project")
    if not isinstance(project, dict):
        raise Stop(3, f"the version is not static: {PYPROJECT} has no table [project]")
    if "version" in project.get("dynamic", []):
        raise Stop(3, f"the version is not static: project.dynamic of {PYPROJECT} lists version")
    version = project.get("version")
    if not isinstance(version, str):
        raise Stop(3, f"the version is not static: the table [project] of {PYPROJECT} has no version")
    return version


def normalized(name: str) -> str:
    """Returns a package name as uv.lock writes it: lower case, each run of - _ . is one -."""
    return re.sub(r"[-_.]+", "-", name).lower()


def table_of(line: str, table: str | None) -> str | None:
    """Returns the table that a line opens, or the table of the line before."""
    match = ARRAY_TABLE.fullmatch(line.rstrip("\r\n")) or TABLE.fullmatch(line.rstrip("\r\n"))
    if match:
        return re.sub(r"\s*\.\s*", ".", match.group(1)).replace('"', "").replace("'", "")
    return table


def with_version(line: str, version: str) -> str:
    """Returns a version line with a new value, and each other part as it was."""
    match = VERSION_LINE.fullmatch(line)
    return match.group(1) + match.group(2) + version + match.group(4)


def edit_pyproject(text: str, version: str) -> str:
    """Returns the text of pyproject.toml with the new version in the table [project]."""
    lines = text.splitlines(keepends=True)
    table = None
    found = []
    for index, line in enumerate(lines):
        table = table_of(line, table)
        if table == "project" and VERSION_LINE.fullmatch(line):
            found.append(index)
    if len(found) != 1:
        raise Stop(3, f"{PYPROJECT} cannot take the version: the table [project] has no line "
                   "version = \"<value>\" that set can edit; no file is changed")
    lines[found[0]] = with_version(lines[found[0]], version)
    return "".join(lines)


def lock_entries(document: dict, name: str) -> list[dict]:
    """Returns the entries of uv.lock with the normalized name."""
    return [package for package in document.get("package", [])
            if isinstance(package, dict) and package.get("name") == name]


def edit_lock(text: str, name: str, version: str) -> str:
    """Returns the text of uv.lock with the new version in the entry of the package name."""
    lines = text.splitlines(keepends=True)
    entry = False
    found = []
    for index, line in enumerate(lines):
        stripped = line.strip()
        if stripped.startswith("["):
            entry = ARRAY_TABLE.fullmatch(stripped) is not None and table_of(stripped, None) == "package"
            entry_name = None
            continue
        if not entry:
            continue
        if re.fullmatch(r"name\s*=\s*\"([^\"]*)\"", stripped):
            entry_name = re.fullmatch(r"name\s*=\s*\"([^\"]*)\"", stripped).group(1)
        elif entry_name == name and VERSION_LINE.fullmatch(line):
            found.append(index)
    if len(found) != 1:
        raise Stop(3, f"{LOCK} cannot take the version: the entry of {name} has no line "
                   "version = \"<value>\" that set can edit; no file is changed")
    lines[found[0]] = with_version(lines[found[0]], version)
    return "".join(lines)


def expected_pyproject(document: dict, version: str) -> dict:
    """Returns the document of pyproject.toml with the new version and each other value."""
    expected = copy.deepcopy(document)
    expected["project"]["version"] = version
    return expected


def expected_lock(document: dict, name: str, version: str) -> dict:
    """Returns the document of uv.lock with the new version in the entry of the package name."""
    expected = copy.deepcopy(document)
    lock_entries(expected, name)[0]["version"] = version
    return expected


def write_text(path: str, text: str, written: list[str]) -> None:
    """Writes the text into the same file, so that the file keeps its mode."""
    try:
        with open(path, "w", encoding="utf-8", newline="") as file:
            file.write(text)
    except OSError as error:
        done = ", ".join(written) if written else "no file"
        raise Stop(1, f"cannot write {path}: {error.strerror}; {done} holds the new version") from None
    written.append(path)


def set_version(version: str, package: str) -> None:
    """Sets the version in pyproject.toml and in the entry of the package in uv.lock."""
    if not VERSION_WORD.fullmatch(version):
        raise Stop(2, f"not a version: '{version}'")
    name = normalized(package)
    pyproject_text = load_text(PYPROJECT)
    pyproject = parse(PYPROJECT, pyproject_text)
    static_version(pyproject)
    try:
        with open(LOCK, encoding="utf-8", newline="") as file:
            lock_text = file.read()
    except FileNotFoundError:
        raise Stop(3, f"no {LOCK}: set writes the version in {PYPROJECT} and {LOCK}; "
                   "no file is changed") from None
    except OSError as error:
        raise Stop(3, f"cannot read {LOCK}: {error.strerror}") from None
    lock = parse(LOCK, lock_text)
    entries = lock_entries(lock, name)
    if len(entries) != 1:
        raise Stop(3, f"{LOCK} has {len(entries)} entries of the package {name} (PACKAGE_NAME "
                   f"{package}), not one; no file is changed")

    # Each edit is checked before a file is written: the new text gives the new version, and
    # each other value stays.
    texts = {
        PYPROJECT: edit_pyproject(pyproject_text, version),
        LOCK: edit_lock(lock_text, name, version),
    }
    expected = {
        PYPROJECT: expected_pyproject(pyproject, version),
        LOCK: expected_lock(lock, name, version),
    }
    for path, text in texts.items():
        if parse(path, text) != expected[path]:
            raise Stop(3, f"{path} cannot take the version: the edit changes another value; "
                       "no file is changed")

    changed: list[str] = []
    for path, text in texts.items():
        if text != (pyproject_text if path == PYPROJECT else lock_text):
            write_text(path, text, changed)
    if not changed:
        print(f"version already {version} — no change")
        return

    # The self-check: the files on disk hold the new version, and each other value as before.
    stale = [path for path in texts if parse(path, load_text(path)) != expected[path]]
    if stale:
        raise Stop(1, f"the self-check failed: {', '.join(stale)} does not hold the version "
                   f"{version} with each other value as before")
    print(f"updated {len(changed)} file(s):")
    for path in changed:
        print(f"  {path}")


def read() -> None:
    """Prints the static version of pyproject.toml."""
    print(static_version(parse(PYPROJECT, load_text(PYPROJECT))))


def main(args: list[str]) -> int:
    try:
        if args[:1] == ["read"]:
            read()
        elif args[:1] == ["set"] and len(args) == 3:
            set_version(args[1], args[2])
        else:
            raise Stop(2, f"unknown act: {' '.join(args)}")
    except Stop as stop:
        print(stop.reason)
        return stop.status
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
