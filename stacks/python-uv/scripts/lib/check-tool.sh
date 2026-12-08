# check-tool.sh — sourced by the operation scripts of this Stack: the check tool of the Stack.
#
# The check tool is ruff, at the version that ../../checks/requirements.txt pins. build installs
# it in its own environment, ../../checks/env/, which git ignores; the operation check only uses
# it: check never builds. The environment is current when its ruff exists and its copy of
# requirements.txt is the same as the pin file.
#
#   check_tool_current          true when the environment of the check tool is current
#   check_tool_build            makes the environment when it is not current, with the uv and
#                               the interpreter of lib/toolchain.sh (call use_uv and use_python
#                               first). It prints "ruff <version>: <path>". Returns 1 when the
#                               install fails.
#   check_tool                  the path of ruff in the environment
#
# Needs lib/toolchain.sh. Runs on bash 3.2, with the BSD tools and the GNU tools.

check_tool_dir="$MS_KIT_STACK_DIR/checks/env"
check_tool_pins="$MS_KIT_STACK_DIR/checks/requirements.txt"
check_tool="$check_tool_dir/bin/ruff"

check_tool_current() {
  [ -x "$check_tool" ] && cmp -s "$check_tool_pins" "$check_tool_dir/requirements.txt"
}

check_tool_build() {
  local version
  if check_tool_current; then
    echo "The check tool is current: $check_tool_dir"
  else
    echo "uv pip install -r $check_tool_pins (the environment of the check tool: $check_tool_dir)"
    rm -rf "$check_tool_dir"
    "$uv" venv -q --no-project --no-python-downloads --python "$python" "$check_tool_dir" || return 1
    "$uv" pip install -q --no-python-downloads --python "$check_tool_dir/bin/python" \
      -r "$check_tool_pins" || return 1
    # The copy of the pin file marks the environment as complete: it is written last.
    cp "$check_tool_pins" "$check_tool_dir/requirements.txt" || return 1
  fi
  version="$("$check_tool" --version 2>/dev/null)" || return 1
  echo "$version: $check_tool"
}
