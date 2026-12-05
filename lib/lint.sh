#!/usr/bin/env bash
# modulize lint — validate shell scripts, JSON syntax, and template completeness.

lint_usage() {
  cat <<'EOF'
Usage:
  modulize lint [directory] [options]

Lint shell scripts for syntax errors, validate JSON files, and detect
unrendered placeholders or CRLF line endings in the module tree.

Options:
  --strict       Treat warnings as errors
  --shellcheck   Run shellcheck if installed
  --dir DIR      Target module directory (default: current directory)
  -h, --help     Show this help

Examples:
  modulize lint
  modulize lint ./MyModule --strict
EOF
}

cmd_lint() {
  local dir='.' strict=0 run_shellcheck=0

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --strict)
        strict=1
        shift
        ;;
      --shellcheck)
        run_shellcheck=1
        shift
        ;;
      --dir)
        [[ $# -ge 2 ]] || die "--dir requires a value"
        dir=$2
        shift 2
        ;;
      --dir=*)
        dir=${1#*=}
        shift
        ;;
      -h | --help)
        lint_usage
        return 0
        ;;
      -*)
        die "unknown option: $1 (try: modulize lint --help)"
        ;;
      *)
        dir=$1
        shift
        ;;
    esac
  done

  [[ -d "$dir" ]] || die "directory not found: $dir"
  dir=$(cd "$dir" && pwd)
  [[ -f "$dir/module.prop" ]] || die "module.prop not found in $dir"

  local errors=0 warnings=0
  lint_error() { errors=$((errors + 1)); error "$*"; }
  lint_warn() { warnings=$((warnings + 1)); warn "$*"; }
  lint_pass() { ok "$*"; }

  info "Linting module at $dir"

  # 1. Check shell script syntax
  local sh_files=()
  while IFS= read -r -d '' file; do
    sh_files+=("$file")
  done < <(find_module_scripts "$dir")

  local sc_available=0
  if [[ "$run_shellcheck" -eq 1 ]]; then
    if have_cmd shellcheck; then
      sc_available=1
    else
      lint_warn 'shellcheck requested but not installed'
    fi
  fi

  if [[ ${#sh_files[@]} -gt 0 ]]; then
    local err_out
    for file in "${sh_files[@]}"; do
      local rel first_line shell_bin='bash' sc_shell='bash'
      rel=$(relative_path "$dir" "$file")
      first_line=$(head -n 1 "$file" 2>/dev/null || true)

      if [[ "$first_line" =~ ^#![[:space:]]*(/sbin/sh|/system/bin/sh|/bin/sh)([[:space:]]|$) ]]; then
        shell_bin='sh'
        sc_shell='sh'
      fi

      if err_out=$("$shell_bin" -n "$file" 2>&1); then
        lint_pass "syntax ok ($shell_bin): $rel"
      else
        lint_error "syntax error in $rel ($shell_bin): $err_out"
      fi

      if [[ "$sc_available" -eq 1 ]]; then
        if err_out=$(shellcheck -e SC2034,SC2154,SC1091 -s "$sc_shell" "$file" 2>&1); then
          lint_pass "shellcheck ok ($sc_shell): $rel"
        else
          lint_warn "shellcheck findings in $rel:\n$err_out"
        fi
      fi

      # Check shebang
      if [[ "$first_line" =~ ^#! ]]; then
        :
      else
        lint_warn "missing shebang in $rel"
      fi
    done
  fi

  # 2. Check JSON validity
  local json_files=()
  while IFS= read -r -d '' file; do
    json_files+=("$file")
  done < <(find "$dir" -type f \
    -not -path "$dir/.git/*" \
    -not -path "$dir/build/*" \
    -not -path "$dir/dist/*" \
    -name '*.json' \
    -print0 2>/dev/null)

  for file in "${json_files[@]}"; do
    local rel json_rc=0
    rel=$(relative_path "$dir" "$file")
    validate_json_file "$file" || json_rc=$?
    if [[ "$json_rc" -eq 0 ]]; then
      lint_pass "valid json: $rel"
    elif [[ "$json_rc" -eq 2 ]]; then
      lint_warn "cannot validate $rel (install jq or python3)"
    else
      lint_error "invalid json syntax in $rel"
    fi
  done

  # 3. Check for unrendered template placeholders
  local unrendered
  unrendered=$(grep -RInE '\{\{[A-Z_]+\}\}' "$dir" \
    --exclude-dir=.git --exclude-dir=build --exclude-dir=dist 2>/dev/null || true)

  if [[ -z "$unrendered" ]]; then
    lint_pass "no unrendered placeholders found"
  else
    lint_error "unrendered template placeholders detected:"
    printf '%s\n' "$unrendered" | sed 's/^/  /' >&2
  fi

  # 4. Check for CRLF line endings
  local crlf_found=()
  for file in "${sh_files[@]}"; do
    if LC_ALL=C grep -q $'\r' "$file" 2>/dev/null; then
      crlf_found+=("$(relative_path "$dir" "$file")")
    fi
  done

  if [[ ${#crlf_found[@]} -eq 0 ]]; then
    lint_pass "line endings: LF (no CRLF found in scripts)"
  else
    lint_error "CRLF line endings detected in: ${crlf_found[*]} (run: modulize doctor --fix)"
  fi

  log ''
  if [[ "$errors" -gt 0 ]]; then
    error "lint found $errors error(s) and $warnings warning(s)"
    return 1
  fi

  if [[ "$strict" -eq 1 && "$warnings" -gt 0 ]]; then
    error "lint found $warnings warning(s) in strict mode"
    return 1
  fi

  if [[ "$warnings" -gt 0 ]]; then
    ok "lint passed with $warnings warning(s)"
  else
    ok "lint passed cleanly"
  fi
}
