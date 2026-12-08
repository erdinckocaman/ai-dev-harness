# check-tools.sh — sourced by the operation scripts of this Stack: the check tools of the Stack.
#
# The tools are the Maven module ../../checks/tools/: Checkstyle, and the ArchUnit rules of this
# Stack (dev.aidevharness.checks), with their versions in its pom.xml. build makes them, and the
# operation check only uses them: check never builds. The build goes to checks/tools/target/,
# which git ignores; its stamp is the classpath file.
#
#   check_tools_current     true when the module is built, and no file of it is newer than its
#                           build
#   check_tools_classpath   prints the classpath of the tools: the classes of the module and the
#                           jars of its dependencies
#   check_tools_build       builds the module when it is not current, with the mvn and the JDK
#                           on PATH (call use_jdk and use_maven first). Returns 1, after the error
#                           lines of the Maven log, when the build fails.
#
# Needs lib/maven-log.sh. Runs on bash 3.2, with the BSD tools and the GNU tools.

check_tools_dir="$MS_KIT_STACK_DIR/checks/tools"
check_tools_stamp="$check_tools_dir/target/classpath.txt"

check_tools_current() {
  [ -s "$check_tools_stamp" ] && [ -d "$check_tools_dir/target/classes" ] \
    && [ -z "$(find "$check_tools_dir/pom.xml" "$check_tools_dir/src" -newer "$check_tools_stamp" -print | head -n 1)" ]
}

check_tools_classpath() {
  printf '%s:%s\n' "$check_tools_dir/target/classes" "$(cat "$check_tools_stamp")"
}

check_tools_build() {
  local log
  if check_tools_current; then
    echo "The check tools are current: $check_tools_dir"
    return 0
  fi
  log="$(maven_log_file check-tools)"
  echo "mvn -B compile dependency:build-classpath for the check tools $check_tools_dir (full log: $log)"
  if ! mvn -B --no-transfer-progress -f "$check_tools_dir/pom.xml" compile dependency:build-classpath \
    -Dmdep.outputFile="$check_tools_stamp" > "$log" 2>&1; then
    rm -f "$check_tools_stamp"
    echo
    echo "The error lines of the Maven log:"
    maven_log_errors "$log"
    return 1
  fi
  # The plugin leaves an unchanged file as it is; the stamp must be newer than the sources.
  touch "$check_tools_stamp"
}
