# build-output.sh — sourced by the operation scripts of this Stack: the record of the build output.
#
# The build output is the environment of the Service, .venv/ at the root of the repository (the
# default of uv, and the folder that detect expects to be ignored by git), and the environment of
# the check tool (lib/check-tool.sh). After a build that passed, build writes the record
# .venv/ms-kit-build.record: the checksums of pyproject.toml and uv.lock, and TOOLCHAIN of the
# manifest. The build output is stale when one of them differs from the record. A source file is
# not in the record: the project is installed in editable mode, and check reads the sources. The
# record compares content, not times: two changes in the same second have the same time.
#
#   build_output_write           writes the record; returns 1 when it cannot
#   build_output_require <op>    returns when the environment of the Service exists and is
#                                current; else exits 3 with the reason, which names build.sh
#
# Runs in the repository of the Service (the entry point makes it the working folder). Needs
# lib/stack.sh of the kit. Runs on bash 3.2, with the BSD tools and the GNU tools.

build_output_dir=".venv"
build_output_record_file="$build_output_dir/ms-kit-build.record"

# build_output_record — prints the record of the build output for the files of today.
build_output_record() {
  local file
  for file in pyproject.toml uv.lock; do
    [ -f "$file" ] || return 1
    printf '%s %s\n' "$file" "$(cksum < "$file")"
  done
  printf 'TOOLCHAIN %s\n' "${MS_KIT_TOOLCHAIN:-}"
}

build_output_write() {
  build_output_record > "$build_output_record_file"
}

build_output_require() {
  local op="$1"
  if [ ! -x "$build_output_dir/bin/python" ] || [ ! -f "$build_output_record_file" ]; then
    stack_result "$op" 3 "no build output in $MS_KIT_REPO ($build_output_dir/): run build.sh first"
  fi
  [ "$(build_output_record 2>/dev/null)" = "$(cat "$build_output_record_file")" ] \
    || stack_result "$op" 3 "the build output is stale: pyproject.toml or uv.lock changed after the last build: run build.sh first"
}
