#!/usr/bin/env bash
# Integration tests: isolated HOME, temporary Git repositories, file transport only.
set -euo pipefail
cli=$(cd "$(dirname "$0")/.." && pwd)/dot_local/bin/executable_realm
root=$(mktemp -d)
trap 'rm -rf -- "$root"' EXIT

isolated() {
  env -i HOME="$home" PATH="$PATH" GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file \
    GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.org \
    GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.org "$@"
}

g() { isolated git -C "$@"; }

advance() {
  local dir=$1 text=$2 tree oid parents=()
  [[ $text == base ]] || parents=(-p main)
  printf '%s' "$text" >"$dir/data"
  g "$dir" add data
  tree=$(g "$dir" write-tree)
  oid=$(g "$dir" commit-tree "$tree" "${parents[@]}" -m "$text")
  g "$dir" update-ref refs/heads/main "$oid"
}

setup() {
  home=$(mktemp -d "$root/XXXXXX")
  repo=$home/atlas
  origin=$home/origin
  g "$home" init -q -b main "$origin"
  advance "$origin" base
  base=$(g "$origin" rev-parse main)
  g "$home" clone -q "$origin" "$repo"
  g "$origin" switch -q --detach
}

expect() {
  local expected=$1 pattern=$2 rc=0 output
  shift 2
  output=$(isolated "$cli" "$@" 2>&1) || rc=$?
  if [[ $rc != "$expected" || $output != *"$pattern"* || $output == *$'\e['* ]]; then
    printf 'realm %s: expected exit %s and %s, got %s:\n%s\n' "$*" "$expected" "$pattern" "$rc" "$output" >&2
    exit 1
  fi
}

preview_then_fast_forward() {
  advance "$origin" remote
  expect 0 'would fast-forward' sync --dry-run atlas
  [[ $(g "$repo" rev-parse main) == "$base" && $(<"$repo/data") == base ]]
  expect 0 'fast-forward main=1' sync atlas
  [[ $(g "$repo" rev-parse main) == "$(g "$origin" rev-parse main)" && $(<"$repo/data") == remote ]]
  expect 0 'current=1' sync atlas
}

push_only_main() {
  advance "$repo" local
  g "$repo" switch -q -c topic "$base"
  echo draft >"$repo/data"
  expect 0 'would push' sync atlas --dry-run
  [[ $(g "$origin" rev-parse main) == "$base" ]]
  expect 0 'push main=1' sync atlas
  [[ $(g "$origin" rev-parse main) == "$(g "$repo" rev-parse main)" ]]
  [[ $(g "$origin" for-each-ref '--format=%(refname)' refs/heads) == refs/heads/main ]]
  [[ $(<"$repo/data") == draft ]]
}

dirty_topic() {
  advance "$origin" remote
  g "$repo" switch -q -c topic
  echo staged >"$repo/data"
  g "$repo" add data
  echo unstaged >"$repo/data"
  expect 0 'topic*' sync atlas
  [[ $(g "$repo" rev-parse main) == "$(g "$origin" rev-parse main)" ]]
  [[ $(g "$repo" branch --show-current) == topic && $(g "$repo" rev-parse HEAD) == "$base" ]]
  [[ $(g "$repo" show :data) == staged && $(<"$repo/data") == unstaged ]]
}

dirty_main_and_other_worktree() {
  advance "$origin" remote
  touch "$repo/draft"
  expect 1 uncommitted sync atlas
  [[ -f $repo/draft ]]
  g "$repo" switch -q -c topic
  g "$repo" worktree add -q "$home/other" main
  expect 1 'another worktree' sync atlas
  [[ $(g "$repo" rev-parse main) == "$base" ]]
}

dirty_main_blocks_push() {
  advance "$repo" local
  echo draft >"$repo/data"
  g "$repo" add data
  expect 1 uncommitted sync atlas
  [[ $(g "$origin" rev-parse main) == "$base" && $(g "$repo" show :data) == draft ]]
}

diverged() {
  advance "$repo" local
  advance "$origin" remote
  local before after
  before=$(g "$repo" rev-parse main)
  after=$(g "$origin" rev-parse main)
  expect 1 diverged sync atlas
  [[ $(g "$repo" rev-parse main) == "$before" && $(g "$origin" rev-parse main) == "$after" ]]
}

continue_after_failure() {
  local other=$home/ubuntu-dev-setup
  g "$home" clone -q -b main "$origin" "$other"
  g "$repo" remote set-url origin "$home/missing"
  advance "$origin" remote
  expect 1 'total=6' status
  [[ $(g "$other" rev-parse origin/main) == "$base" ]]
  expect 1 'review=5' sync
  [[ $(g "$other" rev-parse main) == "$(g "$origin" rev-parse main)" ]]
  expect 1 'fetch:' sync atlas
}

unknown_name_rejected_before_sync() {
  advance "$origin" remote
  expect 2 'Unknown repository' sync atlas unknown
  [[ $(g "$repo" rev-parse main) == "$base" ]]
}

for test in preview_then_fast_forward push_only_main dirty_topic dirty_main_and_other_worktree \
  dirty_main_blocks_push diverged continue_after_failure unknown_name_rejected_before_sync; do
  setup
  "$test"
  printf 'ok: %s\n' "$test"
done
