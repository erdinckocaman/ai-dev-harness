"""Two small text functions: the sample library of the Stack."""

import re

__all__ = ["slugify", "word_count"]

_WORD = re.compile(r"[a-z0-9]+")


def slugify(text: str) -> str:
    """Return the words of the text in lower case, joined with hyphens."""
    return "-".join(_WORD.findall(text.lower()))


def word_count(text: str) -> int:
    """Return the number of words in the text."""
    return len(_WORD.findall(text.lower()))
