# maven-log.sh — sourced by the operation scripts of this Stack: the full log of a Maven run.
#
#   maven_log_file <name>    prints the path of a new, empty temp file for a Maven log.
#   maven_log_errors <log>   prints the [ERROR] lines of the log, without the lines of advice
#                            that Maven adds, at most 30; the last 30 lines of the log when it
#                            has no such line.
#
# Runs on bash 3.2, with the BSD tools and the GNU tools.

maven_log_file() {
  local tmp_dir="${TMPDIR:-/tmp}"
  mktemp "${tmp_dir%/}/$1.XXXXXX"
}

maven_log_errors() {
  local errors
  errors="$(grep -E '^\[ERROR\]' "$1" \
    | grep -vE '^\[ERROR\] *$|Re-run Maven|full stack trace|Help 1|For more information|^\[ERROR\] -> ')"
  if [ -n "$errors" ]; then
    printf '%s\n' "$errors" | head -n 30
  else
    tail -n 30 "$1"
  fi
}
