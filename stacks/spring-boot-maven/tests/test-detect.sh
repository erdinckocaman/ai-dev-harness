#!/usr/bin/env bash
# Tests for the operation detect of this Stack at its neutral entry point, the script of the
# new-project skill (.agents/skills/new-project/scripts/new-project.sh): exit status, report,
# and the service.env and AGENTS.md that it writes. They cover what the conformance test cannot
# know: the discovery of each Stack key from the repository content, and the fit check of the
# one service shape of this Stack:
#
# - a single-module service, and a multi-module reactor with one *-container module;
# - server.port in application.properties, in a YAML server: block, as a placeholder default,
#   and the Spring Boot default 8080;
# - HEALTH_PATH: the Actuator health endpoint when a pom.xml declares the Actuator, else empty
#   with a finding;
# - the root version as the version operation reads it, a version that is not strict, and a
#   Helm appVersion that differs;
# - a repository with no root pom.xml is refused, and detect writes no file.
#
# The test builds a throwaway harness (a copy of kit/, of the new-project skill and of this
# Stack folder only) and throwaway repositories in a temp folder. It never calls a script of the
# Stack folder directly.
#
# Usage: bash <this file>
# Needs git and the BSD or GNU tools; no JDK and no Maven.
set -u
here="$(cd "$(dirname "$0")" && pwd -P)"
stack_dir="$(cd "$here/.." && pwd -P)"
stack="$(basename "$stack_dir")"
root="$(cd "$stack_dir/../.." && pwd -P)"

SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$SANDBOX"' EXIT
export HOME="$SANDBOX/home"
unset MS_KIT_PROJECTS_DIR MS_KIT_STACKS_DIR
REPOS="$HOME/src"
HARNESS="$SANDBOX/harness"
PROJECTS="$HARNESS/projects"
mkdir -p "$REPOS" "$HARNESS/.agents/skills" "$HARNESS/stacks"
cp -R "$root/kit" "$HARNESS/kit"
cp -R "$stack_dir" "$HARNESS/stacks/$stack"
cp -R "$root/.agents/skills/new-project" "$HARNESS/.agents/skills/new-project"
NEW_PROJECT="$HARNESS/.agents/skills/new-project/scripts/new-project.sh"

git_q() { git -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false "$@" >/dev/null 2>&1; }

pass=0
fail=0
report() {
  if [ "$1" = ok ]; then
    pass=$((pass + 1)); printf 'ok   %s\n' "$2"
  else
    fail=$((fail + 1)); printf 'FAIL %s\n     %s\n' "$2" "$3"
  fi
}

# Runs the script from the harness root; output in $out, exit status in $rc.
new_project() {
  out="$(cd "$HARNESS" && bash "$NEW_PROJECT" "$@" 2>&1)"
  rc=$?
}

expect_rc() {
  if [ "$rc" = "$1" ]; then report ok "$2"; else report fail "$2" "exit $rc, expected $1: $out"; fi
}

expect_out() {
  case "$out" in
    *"$1"*) report ok "$2" ;;
    *) report fail "$2" "output lacks '$1': $out" ;;
  esac
}

expect_no_out() {
  case "$out" in
    *"$1"*) report fail "$2" "output has '$1': $out" ;;
    *) report ok "$2" ;;
  esac
}

# write_pom <file> <artifactId> <version> [<modules...>]
# A pom whose <parent> (Spring Boot) has its own artifactId and version, so detect must skip it
# to find the project's own. With POM_ACTUATOR=1, the pom declares the Actuator.
write_pom() {
  local file="$1" artifact="$2" version="$3" modules="" deps=""
  shift 3
  if [ $# -gt 0 ]; then
    modules="    <packaging>pom</packaging>
    <modules>"
    for m in "$@"; do modules="$modules
        <module>$m</module>"; done
    modules="$modules
    </modules>"
  fi
  if [ "${POM_ACTUATOR:-0}" = 1 ]; then
    deps="    <dependencies>
        <dependency>
            <groupId>org.springframework.boot</groupId>
            <artifactId>spring-boot-starter-actuator</artifactId>
        </dependency>
    </dependencies>"
  fi
  mkdir -p "$(dirname "$file")"
  cat >"$file" <<POM
<?xml version="1.0" encoding="UTF-8"?>
<project>
    <modelVersion>4.0.0</modelVersion>
    <parent>
        <groupId>org.springframework.boot</groupId>
        <artifactId>spring-boot-starter-parent</artifactId>
        <version>3.5.6</version>
    </parent>
    <groupId>com.example</groupId>
    <artifactId>$artifact</artifactId>
    <version>$version</version>
$modules
$deps
</project>
POM
}

# write_main <module dir> <class>
write_main() {
  mkdir -p "$1/src/main/java/com/example"
  printf 'package com.example;\n\n@SpringBootApplication\npublic class %s {\n}\n' "$2" \
    >"$1/src/main/java/com/example/$2.java"
}

# git_repo <dir> [<default branch>]: commit the tree; origin/HEAD names the branch.
git_repo() {
  git_q -C "$1" init -q
  git_q -C "$1" add -A
  git_q -C "$1" commit -q -m init
  if [ -n "${2:-}" ]; then
    git -C "$1" update-ref "refs/remotes/origin/$2" HEAD
    git -C "$1" symbolic-ref refs/remotes/origin/HEAD "refs/remotes/origin/$2"
  fi
}

# --- A single-module service with no Actuator -------------------------------------------------

BILLING="$REPOS/billing"
write_pom "$BILLING/pom.xml" billing-service 1.4.2
write_main "$BILLING" BillingApplication
mkdir -p "$BILLING/src/main/resources"
printf 'spring.application.name=billing\nserver.port = 8085\n' \
  >"$BILLING/src/main/resources/application.properties"
git_repo "$BILLING" main

new_project "$BILLING"
expect_rc 0 "single module: the run succeeds"
expect_out "stack: $stack (the one Stack that accepts)" "single module: the Stack accepts it"
out="$(cat "$PROJECTS/billing/service.env")"
expect_out "STACK=$stack
SOURCE_REPO=~/src/billing
DEFAULT_BRANCH=main
SERVICE_NAME=billing-service
SERVICE_PORT=8085
CONTAINER_MODULE=.
MAIN_CLASS=BillingApplication
HELM_CHART=
ROOT_ARTIFACT_ID=billing-service
FILE_HEADER=
HEALTH_PATH=" "single module: service.env holds the values of the repository"
out="$(cat "$PROJECTS/billing/AGENTS.md")"
expect_out "single-module service: \`CONTAINER_MODULE\` is \`.\`" \
  "Known limits records that the service is not a multi-module reactor"
expect_out "\`HEALTH_PATH\` is empty: neither the root" \
  "Known limits records a service with no Actuator"
out="$(cd "$HARNESS" && bash kit/scripts/set-version.sh --project billing 2>&1)"
expect_out "current version: 1.4.2" "the version operation reads the new service.env"
if [ -z "$(git -C "$BILLING" status --porcelain --ignored)" ]; then
  report ok "detect writes no file in the repository"
else
  report fail "detect writes no file in the repository" "$(git -C "$BILLING" status --porcelain --ignored)"
fi

# --- A multi-module service with the Actuator -------------------------------------------------
# Two modules hold a @SpringBootApplication class; the *-container one is the service. A redis
# port comes before the server block, and a later profile document has its own server.port.

ORDERS="$SANDBOX/elsewhere/shop-orders"
write_pom "$ORDERS/pom.xml" shop-orders 2.0.0-SNAPSHOT shop-domain shop-container shop-tools
write_pom "$ORDERS/shop-domain/pom.xml" shop-domain 2.0.0-SNAPSHOT
POM_ACTUATOR=1 write_pom "$ORDERS/shop-container/pom.xml" shop-container 2.0.0-SNAPSHOT
write_main "$ORDERS/shop-container" ShopApplication
write_main "$ORDERS/shop-tools" ToolsApplication
mkdir -p "$ORDERS/shop-container/src/main/resources" "$ORDERS/k8s/helm/shop"
printf -- '---\nspring:\n  data:\n    redis:\n      port: 6379\nserver:\n  port: ${PORT:9010}\n---\nspring.config.activate.on-profile: dev\nserver:\n  port: 1\n' \
  >"$ORDERS/shop-container/src/main/resources/application.yml"
printf 'apiVersion: v2\nname: shop\nversion: 0.1.0\nappVersion: "1.9.0"\n' >"$ORDERS/k8s/helm/shop/Chart.yaml"
git_repo "$ORDERS" develop

new_project --name shop "$ORDERS"
expect_rc 0 "multi module: the run succeeds"
out="$(cat "$PROJECTS/shop/service.env")"
expect_out "SOURCE_REPO=$ORDERS
DEFAULT_BRANCH=develop
SERVICE_NAME=shop
SERVICE_PORT=9010
CONTAINER_MODULE=shop-container
MAIN_CLASS=ShopApplication
HELM_CHART=shop
ROOT_ARTIFACT_ID=shop-orders
FILE_HEADER=
HEALTH_PATH=/actuator/health" "multi module: service.env holds the values of the repository"
out="$(cat "$PROJECTS/shop/AGENTS.md")"
expect_out "\`2.0.0-SNAPSHOT\` is not strict" "Known limits records a version that set-version.sh rejects"
expect_out "\`appVersion\` \`1.9.0\` differs" "Known limits records an appVersion that differs from the root version"
expect_out "the default of \`server.port: \${PORT:9010}\`" "Known limits records a port taken from a placeholder default"
expect_no_out "HEALTH_PATH" "Known limits has no finding for a service with the Actuator"
out="$(cat "$PROJECTS/shop/acceptance-tests/environments/local.env")"
expect_out "baseUrl=http://localhost:9010" "local.env targets the discovered port"

# --- A repository that fits the shape ---------------------------------------------------------

FIT="$REPOS/fit"
write_pom "$FIT/pom.xml" fit 3.1.0 fit-container
POM_ACTUATOR=1 write_pom "$FIT/fit-container/pom.xml" fit-container 3.1.0
write_main "$FIT/fit-container" FitApplication
git_repo "$FIT" main
new_project "$FIT"
expect_rc 0 "a run on a repository that fits succeeds"
expect_out "findings:
  none" "a repository that fits the shape has no findings"
out="$(cat "$PROJECTS/fit/service.env")"
expect_out "SERVICE_PORT=8080" "without server.port, SERVICE_PORT is the Spring Boot default"

# --- The root version, as the version operation reads it --------------------------------------
# set-version.sh takes the first <version> after the root <artifactId>; a <version> written
# above it is not found, and the fit check says so.

EARLY="$REPOS/early-version"
mkdir -p "$EARLY"
cat >"$EARLY/pom.xml" <<'POM'
<project>
    <modelVersion>4.0.0</modelVersion>
    <groupId>com.example</groupId>
    <version>5.0.0</version>
    <artifactId>early-version</artifactId>
    <packaging>pom</packaging>
    <modules>
        <module>early-container</module>
    </modules>
</project>
POM
write_main "$EARLY/early-container" EarlyApplication
git_repo "$EARLY" main
new_project "$EARLY"
expect_rc 0 "a run on a repository whose root version precedes its artifactId succeeds"
expect_out "has no \`<version>\` after its own \`<artifactId>\`: \`set-version.sh\` cannot read the current version" \
  "the fit check reads the root version as set-version.sh does"
out="$(cd "$HARNESS" && bash kit/scripts/set-version.sh --project early-version 2>&1)"
expect_out "could not determine current version" "set-version.sh cannot read that root version either"

# --- HEALTH_PATH: what counts as the Actuator ------------------------------------------------
# An entry of <dependencyManagement> declares no dependency. A management port moves the
# endpoint: the value stays, with a finding.

MANAGED="$REPOS/managed"
POM_ACTUATOR=0 write_pom "$MANAGED/pom.xml" managed 1.0.0 managed-container
awk '/<\/project>/ { print "    <dependencyManagement>\n        <dependencies>\n            <dependency>\n                <groupId>org.springframework.boot</groupId>\n                <artifactId>spring-boot-starter-actuator</artifactId>\n            </dependency>\n        </dependencies>\n    </dependencyManagement>" } { print }' \
  "$MANAGED/pom.xml" >"$MANAGED/pom.xml.new" && mv "$MANAGED/pom.xml.new" "$MANAGED/pom.xml"
write_pom "$MANAGED/managed-container/pom.xml" managed-container 1.0.0
write_main "$MANAGED/managed-container" ManagedApplication
git_repo "$MANAGED" main
new_project --dry-run "$MANAGED"
expect_rc 0 "a run on a repository with the Actuator only in dependencyManagement succeeds"
expect_out "  HEALTH_PATH=
" "the Actuator in dependencyManagement only: HEALTH_PATH is empty"
expect_out "\`HEALTH_PATH\` is empty" "the Actuator in dependencyManagement only: a finding says so"

MGMT="$REPOS/mgmt"
write_pom "$MGMT/pom.xml" mgmt 1.0.0 mgmt-container
POM_ACTUATOR=1 write_pom "$MGMT/mgmt-container/pom.xml" mgmt-container 1.0.0
write_main "$MGMT/mgmt-container" MgmtApplication
mkdir -p "$MGMT/mgmt-container/src/main/resources"
printf 'server:\n  port: 8086\nmanagement:\n  server:\n    port: 9001\n' \
  >"$MGMT/mgmt-container/src/main/resources/application.yml"
git_repo "$MGMT" main
new_project --dry-run "$MGMT"
expect_rc 0 "a run on a repository with a management port succeeds"
expect_out "  HEALTH_PATH=/actuator/health" "a management port: HEALTH_PATH keeps the Actuator endpoint"
expect_out "sets a management port or a base path: check the value" "a management port: a finding says so"

# --- A repository that is not a service of this Stack -----------------------------------------

mkdir -p "$REPOS/no-maven"
printf 'hello\n' >"$REPOS/no-maven/README.md"
git_repo "$REPOS/no-maven" main
new_project "$REPOS/no-maven"
expect_rc 1 "a repository without a root pom.xml is refused"
expect_out "  $stack: refuses: the repository has no root pom.xml" "the refusal gives the reason"
new_project --stack "$stack" "$REPOS/no-maven"
expect_rc 1 "a repository without a root pom.xml is refused with --stack too"
if [ -e "$PROJECTS/no-maven" ]; then
  report fail "a refused repository gets no project folder" "$PROJECTS/no-maven exists"
else
  report ok "a refused repository gets no project folder"
fi

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
