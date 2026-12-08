# toolchain.sh — sourced by the operation scripts of this Stack: find the JDK and Maven that
# TOOLCHAIN of the manifest pins (jdk:<version> maven:<version>), or stop with exit 3.
#
#   use_jdk <op>    The JDK: the first of these that meets the pin.
#                     1. JAVA_HOME, when it is set;
#                     2. the java on PATH;
#                     3. on macOS only, the lookup of the system: /usr/libexec/java_home.
#                   The order is the same on Linux and macOS; macOS adds the last step. A JDK
#                   that does not meet the pin is reported and skipped, also a JAVA_HOME that is
#                   set: the build never runs on it, and the output names it. When no JDK meets it,
#                   the operation could not run (exit 3), and the output lists each JDK found.
#                   On return JAVA_HOME is the JDK, exported, and its bin is first on PATH.
#                   It prints "JDK <version> (<where>): <home>".
#   use_maven <op>  The mvn on PATH, with the JDK of use_jdk. A missing mvn, or a Maven that
#                   does not meet the pin, is exit 3. It prints "Maven <version>: <path>".
#
# Needs lib/stack.sh of the kit. Runs on bash 3.2, with the BSD tools and the GNU tools.

jdk_pin="" jdk_home="" jdk_version="" jdk_where="" jdk_seen=""

# jdk_try <where> <java> [<home>] — uses the JDK of that java when it meets the pin; else adds
# it to jdk_seen and returns 1. Without <home>, the home is java.home of the JDK.
jdk_try() {
  local where="$1" java="$2" home="${3:-}" props version
  if [ ! -x "$java" ]; then
    jdk_seen="$jdk_seen  $where: no java at $java"$'\n'
    return 1
  fi
  props="$("$java" -XshowSettings:properties -version 2>&1)"
  version="$(printf '%s\n' "$props" | sed -n 's/^[[:space:]]*java\.version = //p' | head -n 1)"
  [ -n "$home" ] \
    || home="$(printf '%s\n' "$props" | sed -n 's/^[[:space:]]*java\.home = //p' | head -n 1)"
  if [ -z "$version" ] || [ -z "$home" ]; then
    jdk_seen="$jdk_seen  $where: $java does not run, or gives no java.version"$'\n'
    return 1
  fi
  if ! stack_meets_pin "$version" "$jdk_pin"; then
    jdk_seen="$jdk_seen  $where: JDK $version at $home does not meet jdk:$jdk_pin"$'\n'
    return 1
  fi
  jdk_home="$home" jdk_version="$version" jdk_where="$where"
}

use_jdk() {
  local op="$1" java home
  jdk_pin="$(stack_pin jdk)" \
    || stack_result "$op" 3 "TOOLCHAIN in $MS_KIT_STACK_DIR/manifest.env has no jdk:<version> entry"
  if [ -n "${JAVA_HOME:-}" ]; then
    jdk_try JAVA_HOME "$JAVA_HOME/bin/java" "$JAVA_HOME"
  else
    jdk_seen="$jdk_seen  JAVA_HOME: not set"$'\n'
  fi
  if [ -z "$jdk_home" ]; then
    if java="$(command -v java)"; then
      jdk_try PATH "$java"
    else
      jdk_seen="$jdk_seen  PATH: no java"$'\n'
    fi
  fi
  # java_home falls back to another JDK when none meets -v; jdk_try checks the version again.
  if [ -z "$jdk_home" ] && [ "$(uname -s)" = Darwin ] && [ -x /usr/libexec/java_home ]; then
    if home="$(/usr/libexec/java_home -v "$jdk_pin" 2>/dev/null)"; then
      jdk_try "the macOS system lookup" "$home/bin/java" "$home"
    else
      jdk_seen="$jdk_seen  the macOS system lookup: no JDK $jdk_pin"$'\n'
    fi
  fi
  if [ -z "$jdk_home" ]; then
    echo "The JDKs found, in the order of the lookup:"
    printf '%s' "$jdk_seen"
    stack_result "$op" 3 "no JDK meets the pin jdk:$jdk_pin of the manifest; set JAVA_HOME to a JDK $jdk_pin"
  fi
  if [ -n "$jdk_seen" ]; then
    echo "Skipped:"
    printf '%s' "$jdk_seen"
  fi
  export JAVA_HOME="$jdk_home"
  PATH="$jdk_home/bin:$PATH"
  echo "JDK $jdk_version ($jdk_where): $jdk_home"
}

use_maven() {
  local op="$1" pin mvn version
  pin="$(stack_pin maven)" \
    || stack_result "$op" 3 "TOOLCHAIN in $MS_KIT_STACK_DIR/manifest.env has no maven:<version> entry"
  mvn="$(command -v mvn)" \
    || stack_result "$op" 3 "mvn not found on PATH: the Stack needs Maven $pin (TOOLCHAIN maven:$pin)"
  version="$("$mvn" -B --version 2>&1 | sed -n 's/.*Apache Maven \([0-9][0-9.]*\).*/\1/p' | head -n 1)"
  [ -n "$version" ] || stack_result "$op" 3 "cannot read the version of Maven: $mvn --version"
  stack_meets_pin "$version" "$pin" \
    || stack_result "$op" 3 "Maven $version at $mvn does not meet the pin maven:$pin of the manifest"
  echo "Maven $version: $mvn"
}
