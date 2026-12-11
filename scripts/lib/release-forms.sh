# release-forms.sh — the forms of the version file and of the release tags, for the checks and
# the update script of the harness.
#
# The one place of these forms: each script of scripts/ that reads a version file, a release
# record or a release tag sources this file. Runs on bash 3.2, with the BSD tools and the GNU
# tools.
#
#   one_line <file>    prints the line of the file when the file holds one line, one newline at
#                      the end, and no other byte; else fails. read succeeds only when a newline
#                      ends the first line, and the byte count finds each other byte (a NUL byte,
#                      which read drops, too).
#   is_version <text>  true when the text is a Harness version: a positive whole number in
#                      decimal digits, with no leading zero (docs/harness-interface.md, "The
#                      version file").
#   is_tag <text>      true when the text is a release tag v<H>.<N>: H a Harness version, and N
#                      a whole number in decimal digits with no leading zero. Sets tag_h and
#                      tag_n.
#
# The bracket expressions list their characters; the caller sets LC_ALL=C, so they read bytes.

one_line() {
  local line=""
  IFS= read -r line < "$1" || return 1
  [ "$(($(wc -c < "$1")))" -eq "$((${#line} + 1))" ] || return 1
  printf '%s' "$line"
}

is_version() {
  case "$1" in '' | 0* | *[!0123456789]*) return 1 ;; esac
}

is_tag() {
  local rest
  case "$1" in v*.*) ;; *) return 1 ;; esac
  rest="${1#v}"
  tag_h="${rest%%.*}" tag_n="${rest#*.}"
  is_version "$tag_h" || return 1
  case "$tag_n" in '' | 0?* | *[!0123456789]*) return 1 ;; esac
}
