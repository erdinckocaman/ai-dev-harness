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
# The name line of an entry of uv.lock: name = "<name>".
NAME_LINE = re.compile(r"name\s*=\s*\"([^\"]*)\"")


class Stop(Exception):
    """Ends the run with an exit status and a reason."""

    def __init__(self, status: int, reason: str) -> None:
        super().__init__(reason)
        self.status = status
        self.reason = reason


def load_text(path: str, missing: str | None = None) -> str:
    """Returns the text of a file, with its line ends as they are. A missing file stops with the
    reason missing, when it is given."""
    try:
        with open(path, encoding="utf-8", newline="") as file:
            return file.read()
    except OSError as error:
        if missing is not None and isinstance(error, FileNotFoundError):
            raise Stop(3, missing) from None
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


def pyproject_blocks(lines: list[str]):
    """Yields, for each line of pyproject.toml, the table that holds it."""
    table = None
    for line in lines:
        table = table_of(line, table)
        yield table


def lock_blocks(lines: list[str]):
    """Yields, for each line of uv.lock, "package <name>" when the line is in the [[package]]
    entry of that name, else None."""
    in_package = False
    name = None
    for line in lines:
        stripped = line.strip()
        if stripped.startswith("["):
            in_package = ARRAY_TABLE.fullmatch(stripped) is not None and table_of(stripped, None) == "package"
            name = None
            yield None
            continue
        match = NAME_LINE.fullmatch(stripped) if in_package else None
        if match:
            name = match.group(1)
        yield f"package {name}" if in_package and name is not None else None


def edit_version(path: str, text: str, blocks, block: str, place: str, version: str) -> str:
    """Returns the text with the new version on the one version line of the block. blocks gives
    the block of each line; place names the block in the reason of a stop."""
    lines = text.splitlines(keepends=True)
    version_lines = [index for index, (line, line_block) in enumerate(zip(lines, blocks(lines)))
                     if line_block == block and VERSION_LINE.fullmatch(line)]
    if len(version_lines) != 1:
        raise Stop(3, f"{path} cannot take the version: {place} has no line "
                   "version = \"<value>\" that set can edit; no file is changed")
    index = version_lines[0]
    match = VERSION_LINE.fullmatch(lines[index])
    lines[index] = match.group(1) + match.group(2) + version + match.group(4)
    return "".join(lines)


def lock_entries(document: dict, name: str) -> list[dict]:
    """Returns the entries of uv.lock with the normalized name."""
    return [package for package in document.get("package", [])
            if isinstance(package, dict) and package.get("name") == name]


def with_version(document: dict, holder, version: str) -> dict:
    """Returns a copy of the document with the new version in the table that holder gives, and
    each other value as it was."""
    expected = copy.deepcopy(document)
    holder(expected)["version"] = version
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
    old = {PYPROJECT: load_text(PYPROJECT)}
    pyproject = parse(PYPROJECT, old[PYPROJECT])
    static_version(pyproject)
    old[LOCK] = load_text(LOCK, missing=f"no {LOCK}: set writes the version in {PYPROJECT} and "
                          f"{LOCK}; no file is changed")
    lock = parse(LOCK, old[LOCK])
    entries = lock_entries(lock, name)
    if len(entries) != 1:
        raise Stop(3, f"{LOCK} has {len(entries)} entries of the package {name} (PACKAGE_NAME "
                   f"{package}), not one; no file is changed")

    # Each edit is checked before a file is written: the new text gives the new version, and
    # each other value stays.
    texts = {
        PYPROJECT: edit_version(PYPROJECT, old[PYPROJECT], pyproject_blocks, "project",
                                "the table [project]", version),
        LOCK: edit_version(LOCK, old[LOCK], lock_blocks, f"package {name}",
                           f"the entry of {name}", version),
    }
    expected = {
        PYPROJECT: with_version(pyproject, lambda document: document["project"], version),
        LOCK: with_version(lock, lambda document: lock_entries(document, name)[0], version),
    }
    for path, text in texts.items():
        if parse(path, text) != expected[path]:
            raise Stop(3, f"{path} cannot take the version: the edit changes another value; "
                       "no file is changed")

    changed: list[str] = []
    for path, text in texts.items():
        if text != old[path]:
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
