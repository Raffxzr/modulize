#!/usr/bin/env bash
# Shared helpers for the modulize CLI.

if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  BOLD=$'\033[1m'
  DIM=$'\033[2m'
  RED=$'\033[1;31m'
  GREEN=$'\033[1;32m'
  YELLOW=$'\033[1;33m'
  CYAN=$'\033[1;36m'
  RESET=$'\033[0m'
else
  BOLD='' DIM='' RED='' GREEN='' YELLOW='' CYAN='' RESET=''
fi
export BOLD DIM RED GREEN YELLOW CYAN RESET

log() { printf '%s\n' "$*"; }
info() { printf '%s==>%s %s\n' "${CYAN}" "${RESET}" "$*"; }
ok() { printf '%s✓%s %s\n' "${GREEN}" "${RESET}" "$*"; }
warn() { printf '%s!%s %s\n' "${YELLOW}" "${RESET}" "$*" >&2; }
error() { printf '%sx%s %s\n' "${RED}" "${RESET}" "$*" >&2; }
die() { error "$*"; exit 1; }

have_cmd() { command -v "$1" >/dev/null 2>&1; }

require_cmd() {
  have_cmd "$1" || die "required command not found: $1"
}

trim() {
  local value=$1
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  printf '%s' "$value"
}

slugify() {
  printf '%s' "$1" \
    | tr '[:upper:]' '[:lower:]' \
    | sed -e 's/[[:space:]_]\+/-/g' \
          -e 's/[^a-z0-9._-]//g' \
          -e 's/-\{2,\}/-/g' \
          -e 's/^-//' \
          -e 's/-$//'
}

# Sanitize a directory name into a module id while preserving CamelCase.
module_id_from_name() {
  printf '%s' "$1" \
    | sed -e 's/[[:space:]_]\+/-/g' \
          -e 's/[^A-Za-z0-9._-]//g' \
          -e 's/-\{2,\}/-/g' \
          -e 's/^-//' \
          -e 's/-$//'
}

titleize() {
  local input=$1 word out=()
  input=${input//[-_.]/ }
  for word in $input; do
    out+=("${word^}")
  done
  printf '%s' "${out[*]}"
}

is_tty() { [[ -t 0 && -t 1 ]]; }

prompt() {
  local __var=$1 label=$2 default=${3-} answer
  if [[ -n "$default" ]]; then
    printf '%s [%s]: ' "$label" "$default" >&2
  else
    printf '%s: ' "$label" >&2
  fi
  IFS= read -r answer || answer=''
  [[ -z "$answer" ]] && answer=$default
  printf -v "$__var" '%s' "$answer"
}

confirm() {
  local label=$1 default=${2:-n} answer
  if [[ "$default" == "y" ]]; then
    printf '%s [Y/n]: ' "$label" >&2
  else
    printf '%s [y/N]: ' "$label" >&2
  fi
  IFS= read -r answer || answer=''
  answer=${answer:-$default}
  [[ "$answer" =~ ^[Yy]$ ]]
}

validate_module_id() {
  [[ "$1" =~ ^[A-Za-z][A-Za-z0-9._-]{0,63}$ ]]
}

validate_version() {
  [[ "$1" =~ ^v[0-9][0-9A-Za-z._-]{0,31}$ ]]
}

validate_version_code() {
  [[ "$1" =~ ^[1-9][0-9]{0,9}$ ]]
}

validate_repo() {
  [[ "$1" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]
}

validate_branch() {
  [[ "$1" =~ ^[A-Za-z0-9._/-]+$ ]]
}

validate_min_sdk() {
  [[ "$1" =~ ^[1-9][0-9]?$ ]]
}

# Escape a value so it can be used as a sed replacement with the # delimiter.
_sed_escape() {
  local v=$1
  v=${v//\\/\\\\}
  v=${v//&/\\&}
  v=${v//#/\\#}
  REPLY=$v
}

# Render one template using the MODULE_* / REPO / BRANCH render variables.
render_template() {
  local src=$1 dst=$2 tmp
  [[ -f "$src" ]] || die "template not found: $src"
  mkdir -p "$(dirname "$dst")"
  tmp=$(mktemp "${TMPDIR:-/tmp}/modulize.XXXXXX")

  local e_id e_name e_ver e_code e_author e_desc e_repo e_branch e_sdk e_tmpl e_date e_year
  _sed_escape "${MODULE_ID:-}"; e_id=$REPLY
  _sed_escape "${MODULE_NAME:-}"; e_name=$REPLY
  _sed_escape "${VERSION:-}"; e_ver=$REPLY
  _sed_escape "${VERSION_CODE:-}"; e_code=$REPLY
  _sed_escape "${AUTHOR:-}"; e_author=$REPLY
  _sed_escape "${DESCRIPTION:-}"; e_desc=$REPLY
  _sed_escape "${REPO:-}"; e_repo=$REPLY
  _sed_escape "${BRANCH:-}"; e_branch=$REPLY
  _sed_escape "${MIN_SDK:-}"; e_sdk=$REPLY
  _sed_escape "${TEMPLATE_PROFILE:-}"; e_tmpl=$REPLY
  _sed_escape "${GENERATED_DATE:-}"; e_date=$REPLY
  _sed_escape "${YEAR:-}"; e_year=$REPLY

  sed \
    -e "s#{{MODULE_ID}}#${e_id}#g" \
    -e "s#{{MODULE_NAME}}#${e_name}#g" \
    -e "s#{{VERSION}}#${e_ver}#g" \
    -e "s#{{VERSION_CODE}}#${e_code}#g" \
    -e "s#{{AUTHOR}}#${e_author}#g" \
    -e "s#{{DESCRIPTION}}#${e_desc}#g" \
    -e "s#{{REPO}}#${e_repo}#g" \
    -e "s#{{BRANCH}}#${e_branch}#g" \
    -e "s#{{MIN_SDK}}#${e_sdk}#g" \
    -e "s#{{TEMPLATE}}#${e_tmpl}#g" \
    -e "s#{{GENERATED_DATE}}#${e_date}#g" \
    -e "s#{{YEAR}}#${e_year}#g" \
    "$src" >"$tmp"

  mv "$tmp" "$dst"
}

# Copy a template with placeholder rendering.
copy_template() {
  local src=$1 dst=$2
  render_template "$src" "$dst"
}

# Copy a file without rendering placeholders.
copy_raw() {
  local src=$1 dst=$2 mode=${3:-0644}
  [[ -f "$src" ]] || die "template not found: $src"
  mkdir -p "$(dirname "$dst")"
  install -m "$mode" "$src" "$dst"
}

relative_path() {
  local from=$1 to=$2
  if have_cmd realpath; then
    realpath --relative-to="$from" "$to"
  else
    printf '%s' "$to"
  fi
}

# Read a key=value property from a file (e.g. module.prop)
get_prop() {
  local key=$1 file=$2
  [[ -f "$file" ]] || return 1
  sed -n "s/^${key}=//p" "$file" | tr -d '\r' | head -n 1
}

# Safely set or update a key=value property in a file
set_prop() {
  local key=$1 val=$2 file=$3
  [[ -f "$file" ]] || return 1
  local tmp e_val
  tmp=$(mktemp "${TMPDIR:-/tmp}/modulize_prop.XXXXXX")
  if grep -q "^${key}=" "$file"; then
    _sed_escape "$val"; e_val=$REPLY
    sed "s#^${key}=.*#${key}=${e_val}#" "$file" > "$tmp"
  else
    cat "$file" > "$tmp"
    printf '%s=%s\n' "$key" "$val" >> "$tmp"
  fi
  mv "$tmp" "$file"
}

# Bump a semantic version (e.g. v0.1.0 -> v0.1.1 or v0.2.0 or v1.0.0)
bump_semver() {
  local current=$1 type=${2:-patch}
  local prefix='' clean_v=$current
  if [[ "$clean_v" =~ ^v ]]; then
    prefix='v'
    clean_v=${clean_v#v}
  fi

  # Explicit version provided directly
  if [[ "$type" =~ ^v?[0-9] ]]; then
    if [[ "$type" =~ ^v ]]; then
      printf '%s' "$type"
    else
      printf 'v%s' "$type"
    fi
    return 0
  fi

  local major=0 minor=0 patch=0
  local IFS=.
  read -r major minor patch _ <<< "$clean_v"
  major=${major:-0}
  minor=${minor:-0}
  patch=${patch:-0}

  patch="${patch%%[!0-9]*}"
  [[ "$major" =~ ^[0-9]+$ ]] || major=0
  [[ "$minor" =~ ^[0-9]+$ ]] || minor=0
  [[ "$patch" =~ ^[0-9]+$ ]] || patch=0

  case "$type" in
    patch)
      patch=$((patch + 1))
      ;;
    minor)
      minor=$((minor + 1))
      patch=0
      ;;
    major)
      major=$((major + 1))
      minor=0
      patch=0
      ;;
    *)
      return 1
      ;;
  esac

  printf '%s%d.%d.%d' "${prefix:-v}" "$major" "$minor" "$patch"
}

# Synchronize version, versionCode, and zipUrl in update.json
sync_update_json() {
  local json_file=$1 version=$2 version_code=$3 zip_url=$4
  [[ -f "$json_file" ]] || return 1

  local tmp
  tmp=$(mktemp "${TMPDIR:-/tmp}/modulize_json.XXXXXX")

  if have_cmd jq; then
    jq \
      --arg v "$version" \
      --argjson c "$version_code" \
      --arg z "$zip_url" \
      '.version = $v | .versionCode = $c | .zipUrl = $z' \
      "$json_file" > "$tmp" && mv "$tmp" "$json_file"
    return 0
  fi

  if have_cmd python3; then
    python3 -c "
import json, sys
p = sys.argv[1]
with open(p, 'r') as f:
    d = json.load(f)
d['version'] = sys.argv[2]
d['versionCode'] = int(sys.argv[3])
d['zipUrl'] = sys.argv[4]
with open(p, 'w') as f:
    json.dump(d, f, indent=2)
    f.write('\n')
" "$json_file" "$version" "$version_code" "$zip_url"
    rm -f "$tmp"
    return 0
  fi

  local e_ver e_zip
  _sed_escape "$version"; e_ver=$REPLY
  _sed_escape "$zip_url"; e_zip=$REPLY
  sed \
    -e "s#\"version\": *\"[^\"]*\"#\"version\": \"${e_ver}\"#" \
    -e "s#\"versionCode\": *[0-9]*#\"versionCode\": $version_code#" \
    -e "s#\"zipUrl\": *\"[^\"]*\"#\"zipUrl\": \"${e_zip}\"#" \
    "$json_file" > "$tmp" && mv "$tmp" "$json_file"
}

# Print NUL-delimited shell script paths in a module directory.
find_module_scripts() {
  local dir=$1
  find "$dir" -type f \
    -not -path "$dir/.git/*" \
    -not -path "$dir/build/*" \
    -not -path "$dir/dist/*" \
    \( -name '*.sh' -o -path "$dir/system/bin/*" -o -path "$dir/system/xbin/*" \) \
    -print0 2>/dev/null
}

# Extract owner/repo from module.prop updateJson or git remote origin.
detect_repo_from_module() {
  local dir=$1 repo=''
  local prop_file="$dir/module.prop"
  if [[ -f "$prop_file" ]]; then
    repo=$(sed -n 's#.*raw\.githubusercontent\.com/\([^/]\+/[^/]\+\)/.*#\1#p' "$prop_file" | head -n 1)
  fi
  if [[ -z "$repo" ]]; then
    repo=$(git -C "$dir" config --get remote.origin.url 2>/dev/null \
      | sed -E 's#.*github\.com[:/]([^/]+/[^/.]+)(\.git)?#\1#' || true)
  fi
  printf '%s' "$repo"
}

# Extract branch from module.prop updateJson, supporting nested branch names.
detect_branch_from_module() {
  local dir=$1 repo=$2 branch=''
  local prop_file="$dir/module.prop"
  if [[ -f "$prop_file" && -n "$repo" ]]; then
    branch=$(sed -n "s#.*raw\.githubusercontent\.com/${repo}/\(.*\)/update\.json#\1#p" "$prop_file" | head -n 1)
  fi
  printf '%s' "${branch:-main}"
}

# Validate JSON syntax using jq or python3.
# Returns 0 if valid, 1 if invalid, 2 if no JSON tool is available.
validate_json_file() {
  local file=$1
  if have_cmd jq; then
    jq -e . "$file" >/dev/null 2>&1 && return 0 || return 1
  elif have_cmd python3; then
    python3 -m json.tool "$file" >/dev/null 2>&1 && return 0 || return 1
  fi
  return 2
}

# Read a top-level field from a JSON file as a string.
read_json_field() {
  local file=$1 key=$2
  if have_cmd jq; then
    jq -r --arg k "$key" '.[$k] // empty' "$file" 2>/dev/null || true
    return 0
  elif have_cmd python3; then
    python3 -c '
import json, sys
with open(sys.argv[1], "r") as f:
    d = json.load(f)
v = d.get(sys.argv[2], "")
if v is not None:
    print(v)
' "$file" "$key" 2>/dev/null || true
    return 0
  fi
  return 1
}
