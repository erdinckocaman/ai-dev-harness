#!/usr/bin/env bash
#
# detect.sh — the operation detect of this Stack (../../CONTRACT.md, "detect"): tell if a
# repository is a service of this Stack, and give the service.env values of the Stack for it.
# The entry point is the script of the new-project skill
# (.agents/skills/new-project/scripts/new-project.sh); no other caller runs it directly.
#
# Usage: detect.sh <repository path>
#
# A repository is a service of this Stack when it has a root pom.xml: a Maven project. The values
# come from the repository content: the pom.xml files, the @SpringBootApplication class, the
# application configuration of the container module, and k8s/helm/. The fit check then finds
# where the repository does not fit the one service shape of this Stack: a Maven reactor with
# one container module, an optional Helm chart, and strict MAJOR.MINOR.PATCH versions.
# HEALTH_PATH is the Actuator health endpoint when the root pom.xml or the pom.xml of the
# container module declares the Actuator in its <dependencies>.
#
# Output on exit 0: one KEY=value line for each key of SERVICE_ENV_KEYS of the manifest, in the
# line format of service.env and with an empty value when the key is not found, then one
# "finding: <text>" line for each finding. FILE_HEADER is never found: the owner sets it.
#
# Exit status: 0 a service of this Stack; 1 not a service of this Stack (the last line gives the
# reason); 2 a wrong argument. It writes no file. Runs on bash 3.2, with the BSD or GNU tools.

set -euo pipefail

# shellcheck source=/dev/null
source "$MS_KIT_LIB_DIR/stack.sh"
# shellcheck source=lib/pom.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/lib/pom.sh"

[ $# -eq 1 ] || stack_result detect 2 "one argument, the path of the repository; got $#"
repo="$1"
[ -d "$repo" ] || stack_result detect 2 "no folder at $repo"
repo="$(cd "$repo" && pwd -P)"
[ -f "$repo/pom.xml" ] ||
  stack_result detect 1 "the repository has no root pom.xml: it is not a Maven project"

findings=()
finding() { findings+=("$1"); }

# find_in_repo <find expression...>: find in the repository, without build output and git data.
find_in_repo() {
  find "$repo" \( -name target -o -name .git -o -name node_modules \) -prune -o "$@"
}

# A YAML or properties value without its trailing comment, its trailing spaces and its quotes.
clean_value() {
  sed -E 's/[[:space:]]+#.*$//; s/[[:space:]]+$//; s/^["'\'']//; s/["'\'']$//'
}

# --- ROOT_ARTIFACT_ID: the root pom's own <artifactId>, the first one outside <parent> ---------

pom_own() {
  awk -v tag="$1" '
    /<parent>/ { in_parent = 1 }
    in_parent { if (/<\/parent>/) in_parent = 0; next }
    match($0, "<" tag ">[^<]+</" tag ">") {
      print substr($0, RSTART + length(tag) + 2, RLENGTH - 2 * length(tag) - 5); exit
    }
  ' "$repo/pom.xml"
}
root_artifact_id="$(pom_own artifactId)"
[ -n "$root_artifact_id" ] ||
  finding "\`ROOT_ARTIFACT_ID\` is empty: the root \`pom.xml\` has no \`<artifactId>\` of its own. \`set-version.sh\` needs it."
root_version=""
[ -z "$root_artifact_id" ] || root_version="$(pom_root_version "$repo/pom.xml" "$root_artifact_id")"

# --- CONTAINER_MODULE and MAIN_CLASS: the @SpringBootApplication classes under src/main ---------

mains=()
while IFS= read -r file; do
  mains+=("${file#"$repo"/}")
done < <(find_in_repo -type f \( -name '*.java' -o -name '*.kt' \) -path '*/src/main/*' -print0 2>/dev/null |
  xargs -0 grep -lE '^[[:space:]]*@SpringBootApplication' 2>/dev/null | LC_ALL=C sort)

# The module of a source file under src/main ("." is the root).
module_of() {
  case "$1" in
    src/main/*) echo . ;;
    *) echo "${1%%/src/main/*}" ;;
  esac
}

modules=()
for file in ${mains[@]+"${mains[@]}"}; do
  module="$(module_of "$file")"
  case " ${modules[*]-} " in *" $module "*) ;; *) modules+=("$module") ;; esac
done

container_module=""
if [ ${#modules[@]} -eq 1 ]; then
  container_module="${modules[0]}"
elif [ ${#modules[@]} -gt 1 ]; then
  containers=()
  for module in "${modules[@]}"; do
    case "$module" in *-container) containers+=("$module") ;; esac
  done
  if [ ${#containers[@]} -eq 1 ]; then
    container_module="${containers[0]}"
  else
    finding "\`CONTAINER_MODULE\` is empty: ${#modules[@]} modules hold a \`@SpringBootApplication\` class (${modules[*]}). \`run-local.sh\` needs the one it launches."
  fi
else
  finding "\`CONTAINER_MODULE\` and \`MAIN_CLASS\` are empty: no \`@SpringBootApplication\` class under \`src/main\`. \`run-local.sh\` needs \`CONTAINER_MODULE\`, the module it launches."
fi

# --- MAIN_CLASS, SERVICE_NAME and SERVICE_PORT: from the container module ----------------------

main_class=""
service_name=""
service_port=""
if [ -n "$container_module" ]; then
  classes=()
  for file in "${mains[@]}"; do
    [ "$(module_of "$file")" = "$container_module" ] || continue
    file="$(basename "$file")"
    classes+=("${file%.*}")
  done
  if [ ${#classes[@]} -eq 1 ]; then
    main_class="${classes[0]}"
  else
    finding "\`MAIN_CLASS\` is empty: ${#classes[@]} classes carry \`@SpringBootApplication\` in \`$container_module\`."
  fi

  if [ "$container_module" = . ]; then
    service_name="$root_artifact_id"
    resources="src/main/resources"
    finding "A single-module service: \`CONTAINER_MODULE\` is \`.\`, the root project, which \`run-local.sh\` launches with \`mvn -pl .\`; the kit assumes a multi-module reactor."
  else
    service_name="$(basename "$container_module")"
    service_name="${service_name%-container}"
    resources="$container_module/src/main/resources"
  fi

  # server.port of the module's base configuration, as written: the first YAML document's
  # server: block (or a flat server.port key), else application.properties.
  port_raw=""
  port_file=""
  for file in application.yml application.yaml application.properties; do
    [ -f "$repo/$resources/$file" ] || continue
    case "$file" in
      *.properties)
        port_raw="$(sed -n -E 's/^[[:space:]]*server\.port[[:space:]]*[=:][[:space:]]*//p' \
          "$repo/$resources/$file" | head -n 1 | clean_value)" ;;
      *)
        port_raw="$(awk '
          /^---/ { if (content) exit; next }
          /^[[:space:]]*(#|$)/ { next }
          { content = 1 }
          /^[^[:space:]]/ {
            in_server = ($0 ~ /^server:[[:space:]]*(#.*)?$/)
            child = 0
            if ($0 ~ /^server\.port:/) { sub(/^server\.port:[[:space:]]*/, ""); print; exit }
            next
          }
          in_server {
            match($0, /^[[:space:]]+/)
            if (!child) child = RLENGTH
            if (RLENGTH == child && $0 ~ /^[[:space:]]+port:/) {
              sub(/^[[:space:]]+port:[[:space:]]*/, ""); print; exit
            }
          }
        ' "$repo/$resources/$file" | clean_value)" ;;
    esac
    if [ -n "$port_raw" ]; then
      port_file="$resources/$file"
      break
    fi
  done
  if [ -z "$port_raw" ]; then
    service_port=8080
  elif [[ "$port_raw" =~ ^[0-9]+$ ]]; then
    service_port="$port_raw"
  elif [[ "$port_raw" =~ ^\$\{[A-Za-z0-9_.-]+:([0-9]+)\}$ ]]; then
    service_port="${BASH_REMATCH[1]}"
    finding "\`SERVICE_PORT\` is \`$service_port\`, the default of \`server.port: $port_raw\` in \`$port_file\`: an environment that sets the variable moves the port."
  else
    finding "\`SERVICE_PORT\` is empty: \`server.port\` in \`$port_file\` is \`$port_raw\`, not a literal port. \`run-local.sh\` and \`acceptance-tests/environments/local.env\` need it."
  fi
fi

# --- HELM_CHART: the one chart under k8s/helm/ ------------------------------------------------

charts=()
for dir in "$repo"/k8s/helm/*/; do
  [ -d "$dir" ] && charts+=("$(basename "$dir")")
done
helm_chart=""
if [ ${#charts[@]} -eq 1 ]; then
  helm_chart="${charts[0]}"
elif [ ${#charts[@]} -gt 1 ]; then
  finding "\`HELM_CHART\` is empty: \`k8s/helm/\` holds ${#charts[@]} charts (${charts[*]})."
fi

# --- HEALTH_PATH: the Actuator health endpoint, when the service declares the Actuator ---------
# Only the root pom.xml and the pom.xml of the container module count, and only their
# <dependencies>: an entry of <dependencyManagement> adds no dependency.

# declares_actuator <pom.xml>: true when the pom declares spring-boot-starter-actuator outside
# <dependencyManagement>.
declares_actuator() {
  [ -f "$1" ] || return 1
  awk '
    /<dependencyManagement>/ { managed = 1 }
    /<\/dependencyManagement>/ { managed = 0; next }
    !managed && /<artifactId>[[:space:]]*spring-boot-starter-actuator[[:space:]]*<\/artifactId>/ { found = 1 }
    END { exit !found }
  ' "$1"
}

health_path=""
if declares_actuator "$repo/pom.xml" ||
  { [ -n "$container_module" ] && declares_actuator "$repo/$container_module/pom.xml"; }; then
  health_path=/actuator/health
  # A management port or a base path moves the endpoint: start probes the path on SERVICE_PORT.
  for file in application.yml application.yaml application.properties; do
    [ -n "$container_module" ] && [ -f "$repo/$resources/$file" ] || continue
    if grep -qE 'base-path|management\.server\.port' "$repo/$resources/$file" ||
      awk '
        /^management:/ { in_management = 1; next }
        /^[^[:space:]#]/ { in_management = 0 }
        in_management && /^[[:space:]]+server:/ { found = 1 }
        END { exit !found }
      ' "$repo/$resources/$file"; then
      finding "\`HEALTH_PATH\` is \`/actuator/health\`, the default Actuator health endpoint, but \`$resources/$file\` sets a management port or a base path: check the value. \`run-local.sh\` probes it on \`SERVICE_PORT\`."
      break
    fi
  done
else
  finding "\`HEALTH_PATH\` is empty: neither the root \`pom.xml\` nor the \`pom.xml\` of the container module declares \`spring-boot-starter-actuator\`, so the service has no Actuator health endpoint. \`run-local.sh\` then takes any HTTP response on \`/\` as the answer of the service."
fi

# --- Fit check: the version -------------------------------------------------------------------
# The root version comes from pom_root_version, the reader of the version operation.

if [ -z "$root_version" ]; then
  finding "The root \`pom.xml\` has no \`<version>\` after its own \`<artifactId>\`: \`set-version.sh\` cannot read the current version."
elif ! [[ "$root_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  finding "The root version \`$root_version\` is not strict \`MAJOR.MINOR.PATCH\`: \`set-version.sh\` rejects it."
fi
for chart in ${charts[@]+"${charts[@]}"}; do
  chart_file="k8s/helm/$chart/Chart.yaml"
  [ -f "$repo/$chart_file" ] || continue
  app_version="$(sed -n -E 's/^[[:space:]]*appVersion:[[:space:]]*//p' "$repo/$chart_file" |
    head -n 1 | clean_value)"
  if [ -z "$app_version" ]; then
    finding "\`$chart_file\` has no \`appVersion\`: \`set-version.sh\` stops on it."
  elif [ -n "$root_version" ] && [ "$app_version" != "$root_version" ]; then
    finding "The Helm \`appVersion\` \`$app_version\` differs from the root version \`$root_version\` (\`$chart_file\`): a \`set-version.sh\` run rewrites it."
  fi
done

# --- Output -----------------------------------------------------------------------------------

printf 'SERVICE_NAME=%s\n' "$service_name"
printf 'SERVICE_PORT=%s\n' "$service_port"
printf 'CONTAINER_MODULE=%s\n' "$container_module"
printf 'MAIN_CLASS=%s\n' "$main_class"
printf 'HELM_CHART=%s\n' "$helm_chart"
printf 'ROOT_ARTIFACT_ID=%s\n' "$root_artifact_id"
printf 'FILE_HEADER=\n'
printf 'HEALTH_PATH=%s\n' "$health_path"
for text in ${findings[@]+"${findings[@]}"}; do
  printf 'finding: %s\n' "$text"
done
