from text_tools import slugify, word_count


def test_slugify_joins_the_words_in_lower_case() -> None:
    assert slugify("Hello World") == "hello-world"


def test_slugify_drops_the_punctuation() -> None:
    assert slugify("  Ready, set... go!  ") == "ready-set-go"


def test_word_count_counts_the_words() -> None:
    assert word_count("one two, three") == 3
