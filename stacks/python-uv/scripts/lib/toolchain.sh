# toolchain.sh — sourced by the operation scripts of this Stack: find uv and the interpreter that
# TOOLCHAIN of the manifest pins (python:<version> uv:<version>), or stop with exit 3.
#
#   use_uv <op>      The uv on PATH. A missing uv, or a uv that does not meet the pin, is exit 3.
#                    It prints "uv <version>: <path>" and sets uv to the path.
#   use_python <op>  The interpreter that uv finds for the pin, in this order: the interpreters
#                    that uv manages, then the interpreters on PATH (uv python find --system).
#                    uv never downloads one. No interpreter of the pin is exit 3. It prints
#                    "Python <version>: <path>" and sets python to the path. Call use_uv first.
#
# The lookup is the same on Linux and macOS. No operation downloads an interpreter: the file
# exports UV_PYTHON_DOWNLOADS=never, and each command gives uv --no-python-downloads too. The file
# also unsets each variable of the caller that changes where uv finds the interpreter, where it
# puts the environment of the Service, or what it installs, so that the environment is the one
# that uv.lock states, in .venv/ at the root of the repository.
#
# Needs lib/stack.sh of the kit. Runs on bash 3.2, with the BSD tools and the GNU tools.

export UV_PYTHON_DOWNLOADS=never
unset UV_PYTHON UV_SYSTEM_PYTHON UV_MANAGED_PYTHON UV_NO_MANAGED_PYTHON VIRTUAL_ENV \
  UV_PROJECT UV_PROJECT_ENVIRONMENT UV_WORKING_DIR UV_FROZEN UV_LOCKED UV_NO_SYNC \
  UV_NO_DEV UV_NO_DEFAULT_GROUPS UV_NO_EDITABLE UV_NO_INSTALL_PROJECT UV_NO_INSTALL_LOCAL

uv="" python=""

use_uv() {
  local op="$1" pin version
  pin="$(stack_pin uv)" \
    || stack_result "$op" 3 "TOOLCHAIN in $MS_KIT_STACK_DIR/manifest.env has no uv:<version> entry"
  uv="$(command -v uv)" \
    || stack_result "$op" 3 "uv not found on PATH: the Stack needs uv $pin (TOOLCHAIN uv:$pin)"
  # "uv 0.13.13 (f213d1e48 2026-12-04 aarch64-apple-darwin)"
  version="$("$uv" --version 2>/dev/null | sed -n 's/^uv \([0-9][0-9.]*\).*/\1/p' | head -n 1)"
  [ -n "$version" ] || stack_result "$op" 3 "cannot read the version of uv: $uv --version"
  stack_meets_pin "$version" "$pin" \
    || stack_result "$op" 3 "uv $version at $uv does not meet the pin uv:$pin of the manifest"
  echo "uv $version: $uv"
}

use_python() {
  local op="$1" pin found version
  pin="$(stack_pin python)" \
    || stack_result "$op" 3 "TOOLCHAIN in $MS_KIT_STACK_DIR/manifest.env has no python:<version> entry"
  # From /: inside the repository, uv python find gives the interpreter of .venv/.
  if ! found="$(cd / && "$uv" python find --system --no-project --no-python-downloads "$pin" 2>&1)"; then
    printf '%s\n' "$found"
    stack_result "$op" 3 "no interpreter meets the pin python:$pin of the manifest, in the interpreters that uv manages or on PATH; no operation downloads one: install it, for example with: uv python install $pin"
  fi
  found="$(printf '%s\n' "$found" | tail -n 1)"
  version="$("$found" -c 'import sys; print("%d.%d.%d" % sys.version_info[:3])' 2>/dev/null)"
  [ -n "$version" ] || stack_result "$op" 3 "the interpreter $found does not run"
  stack_meets_pin "$version" "$pin" \
    || stack_result "$op" 3 "Python $version at $found does not meet the pin python:$pin of the manifest"
  python="$found"
  echo "Python $version: $python"
}
