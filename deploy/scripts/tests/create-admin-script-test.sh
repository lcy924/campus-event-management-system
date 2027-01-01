#!/usr/bin/env bash
set -Eeuo pipefail

TEST_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_PATH="$(cd -- "$TEST_DIR/.." && pwd)/create-admin.sh"

# shellcheck source=../create-admin.sh
source "$SCRIPT_PATH"

pass() {
  printf 'PASS: %s\n' "$1"
}

create_fake_docker() {
  local fake_bin=$1

  mkdir -p -- "$fake_bin"
  cat > "$fake_bin/docker" <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
[[ "${1:-}" == "compose" ]]
cat >/dev/null
printf 'synthetic fake docker completed\n'
EOF
  chmod +x "$fake_bin/docker"
}

test_secret_reader_preserves_spaces() {
  local expected=$'  synthetic shell test value  '
  local actual=''

  read_secret "ignored prompt: " actual <<< "$expected"

  [[ "$actual" == "$expected" ]]
  passwords_match "$actual" "$expected"
  ! passwords_match "$actual" "${expected#  }"
  ! passwords_match "$actual" "${expected%  }"
  pass "secret reader preserves leading and trailing spaces"
}

test_script_rejects_password_mismatch_before_docker() {
  local username='prod.ops'
  local first=$'  synthetic-first-value  '
  local second=$'  synthetic-second-value  '
  local output=''
  local status=0

  set +e
  output=$(printf '%s\n%s\n%s\n' "$username" "$first" "$second" | bash "$SCRIPT_PATH" 2>&1)
  status=$?
  set -e

  [[ "$status" -eq 2 ]]
  [[ "$output" == *"Passwords do not match."* ]]
  [[ "$output" != *"Production admin created"* ]]
  pass "mismatched password confirmation fails before backend execution"
}

test_script_rejects_reserved_demo_names() {
  local candidate=''
  local output=''
  local status=0

  for candidate in admin ADMIN student Student; do
    set +e
    output=$(printf '%s\n' "$candidate" | bash "$SCRIPT_PATH" 2>&1)
    status=$?
    set -e

    [[ "$status" -eq 2 ]]
    [[ "$output" == *"reserved demo account"* ]]
    [[ "$output" != *"Production admin created"* ]]
  done
  pass "reserved demo usernames are rejected before password input"
}

test_script_rejects_invalid_usernames() {
  local candidate=''
  local output=''
  local status=0

  for candidate in '-leading-hyphen' "ops'; DROP TABLE app_user; --"; do
    set +e
    output=$(printf '%s\n' "$candidate" | bash "$SCRIPT_PATH" 2>&1)
    status=$?
    set -e

    [[ "$status" -eq 2 ]]
    [[ "$output" != *"Production admin created"* ]]
  done
  pass "invalid and SQL-metacharacter usernames are rejected"
}

test_xtrace_does_not_leak_mismatched_passwords() {
  local username='prod.ops'
  local first='synthetic xtrace mismatch password one'
  local second='synthetic xtrace mismatch password two'
  local temp_dir=''
  local stdout_file=''
  local stderr_file=''
  local stdout=''
  local stderr=''
  local status=0

  temp_dir=$(mktemp -d)
  create_fake_docker "$temp_dir/bin"
  stdout_file="$temp_dir/stdout"
  stderr_file="$temp_dir/stderr"

  set +e
  printf '%s\n%s\n%s\n' "$username" "$first" "$second" |
    PATH="$temp_dir/bin:$PATH" \
      ENV_FILE="$temp_dir/synthetic.env" \
      PS4='+ ' \
      bash -x "$SCRIPT_PATH" >"$stdout_file" 2>"$stderr_file"
  status=$?
  set -e

  stdout=$(<"$stdout_file")
  stderr=$(<"$stderr_file")
  rm -rf -- "$temp_dir"

  [[ "$status" -eq 2 ]]
  [[ "$stderr" == *"+ set +x"* ]]
  [[ "$stderr" == *"Passwords do not match."* ]]
  [[ "$stdout" != *"synthetic fake docker completed"* ]]
  [[ "$stdout" != *"$first"* ]]
  [[ "$stdout" != *"$second"* ]]
  [[ "$stderr" != *"$first"* ]]
  [[ "$stderr" != *"$second"* ]]
  pass "bash -x mismatch path fails safely without leaking synthetic passwords"
}

test_xtrace_is_disabled_before_success_path_secrets() {
  local username='prod.ops'
  local password='synthetic xtrace success password 2026'
  local temp_dir=''
  local stdout_file=''
  local stderr_file=''
  local stdout=''
  local stderr=''
  local trace_lines=''
  local stdout_has_trace=0
  local status=0

  temp_dir=$(mktemp -d)
  create_fake_docker "$temp_dir/bin"
  stdout_file="$temp_dir/stdout"
  stderr_file="$temp_dir/stderr"

  set +e
  printf '%s\n%s\n%s\n' "$username" "$password" "$password" |
    PATH="$temp_dir/bin:$PATH" \
      ENV_FILE="$temp_dir/synthetic.env" \
      PS4='+ ' \
      bash -x "$SCRIPT_PATH" >"$stdout_file" 2>"$stderr_file"
  status=$?
  set -e

  stdout=$(<"$stdout_file")
  stderr=$(<"$stderr_file")
  trace_lines=$(grep '^+ ' "$stderr_file" || true)
  if grep -q '^+ ' "$stdout_file"; then
    stdout_has_trace=1
  fi
  rm -rf -- "$temp_dir"

  [[ "$status" -eq 0 ]]
  [[ "$stdout" == *"synthetic fake docker completed"* ]]
  [[ "$trace_lines" == "+ set +x" ]]
  [[ "$stdout_has_trace" -eq 0 ]]
  [[ "$stdout" != *"$password"* ]]
  [[ "$stderr" != *"$password"* ]]
  pass "bash -x success path disables tracing before reading or piping synthetic password"
}

test_normal_success_path_does_not_enable_xtrace() {
  local username='prod.ops'
  local password='synthetic normal success password 2026'
  local temp_dir=''
  local stdout_file=''
  local stderr_file=''
  local stdout=''
  local stderr=''
  local trace_lines=''
  local status=0

  temp_dir=$(mktemp -d)
  create_fake_docker "$temp_dir/bin"
  stdout_file="$temp_dir/stdout"
  stderr_file="$temp_dir/stderr"

  set +e
  printf '%s\n%s\n%s\n' "$username" "$password" "$password" |
    PATH="$temp_dir/bin:$PATH" \
      ENV_FILE="$temp_dir/synthetic.env" \
      PS4='+ ' \
      bash "$SCRIPT_PATH" >"$stdout_file" 2>"$stderr_file"
  status=$?
  set -e

  stdout=$(<"$stdout_file")
  stderr=$(<"$stderr_file")
  trace_lines=$(grep '^+ ' "$stdout_file" "$stderr_file" || true)
  rm -rf -- "$temp_dir"

  [[ "$status" -eq 0 ]]
  [[ "$stdout" == *"synthetic fake docker completed"* ]]
  [[ -z "$trace_lines" ]]
  [[ "$stdout" != *"$password"* ]]
  [[ "$stderr" != *"$password"* ]]
  pass "normal success path does not enable xtrace or expose synthetic password"
}

test_secret_reader_preserves_spaces
test_script_rejects_password_mismatch_before_docker
test_script_rejects_reserved_demo_names
test_script_rejects_invalid_usernames
test_xtrace_does_not_leak_mismatched_passwords
test_xtrace_is_disabled_before_success_path_secrets
test_normal_success_path_does_not_enable_xtrace

printf 'All create-admin shell tests passed.\n'
