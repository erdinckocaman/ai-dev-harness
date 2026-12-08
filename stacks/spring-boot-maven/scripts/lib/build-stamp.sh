# build-stamp.sh — sourced by the operation scripts of this Stack: the stamp of a complete build.
#
# build writes the stamp after a build that passed: target/ms-kit-build.stamp in the source
# repository (git ignores target/, and mvn clean removes it). The stamp holds the list of the
# files of the repository at the build. start builds only when the build output is not current.
#
#   build_stamp_write     writes the stamp
#   build_stamp_current   true when the stamp exists, the files of the repository are the files
#                         of its list (no file added or deleted), and no file is newer than it
#
# The files of the repository: each file, except in the folders target/ and node_modules/ and
# in a hidden folder other than .mvn/. Runs in the source repository. Runs on bash 3.2, with the
# BSD tools and the GNU tools.

build_stamp_file="target/ms-kit-build.stamp"

# build_stamp__files [<find test>...] — prints the files of the repository, sorted; with a test,
# only the files that pass it.
build_stamp__files() {
  find . \( -name target -o -name node_modules -o \( -name '.?*' ! -name .mvn \) \) -prune \
    -o -type f "$@" -print | LC_ALL=C sort
}

build_stamp_write() {
  local files
  files="$(build_stamp__files)" || return 1
  mkdir -p target && printf '%s\n' "$files" > "$build_stamp_file"
}

build_stamp_current() {
  [ -f "$build_stamp_file" ] || return 1
  [ "$(build_stamp__files)" = "$(cat "$build_stamp_file")" ] || return 1
  [ -z "$(build_stamp__files -newer "$build_stamp_file" | head -n 1)" ]
}
