#!/usr/bin/bash

readonly KITSH_YAML_SH='https://raw.githubusercontent.com/klapptnot/kitsh/main/lib/yaml.sh'
readonly THIS_SCRIPT="$(realpath -LE "${0}")"
readonly YAML_SH_PATH="${THIS_SCRIPT%/*}/yaml.sh"
declare -gr MIRKOP_FIELD_REGEX='\{(\{?[^}%]*\}?)\}'
declare -gA MIRKOP_STYLES=()
declare -gA MIRKOP_MODULES=()

declare -g MIRKOP_PS1=''
declare -g MIRKOP_PS2=''
declare -g MIRKOP_PST=''
declare -g MIRKOP_PSR=''
declare -g MIRKOP_PSH=''
declare -gi MIRKOP_PSR_FLEN=0
declare -gi MIRKOP_PST_FLEN=0
declare -gi MIRKOP_PSH_FLEN=0
declare -ga MIRKOP_PS1_MODS=()
declare -ga MIRKOP_PS2_MODS=()
declare -ga MIRKOP_PST_MODS=()
declare -ga MIRKOP_PSR_MODS=()
declare -ga MIRKOP_PSH_MODS=()

declare -gi MIRKOP_HAS_PS2=0
declare -gi MIRKOP_HAS_PSR=0
declare -gi MIRKOP_HAS_PST=0
declare -gi MIRKOP_HAS_PSH=0

declare -gi MIRKOP_TINT_MASK=''
declare -gi MIRKOP_CMD_IGNORE=0
declare -g MIRKOP_PST_FMT=''
declare -g MIRKOP_PSH_FMT='\x1b[%dC%s\n'
declare -g MIRKOP_LOCALITY='local'

if [[ -t 1 ]]; then
  readonly CLR_RED='\x1b[31m'
  readonly CLR_YEL='\x1b[33m'
  readonly CLR_GRN='\x1b[32m'
  readonly CLR_RST='\x1b[0m'
else
  readonly CLR_RED='ERROR: '
  readonly CLR_YEL='WARNING: '
  readonly CLR_GRN=''
  readonly CLR_RST=''
fi

function die {
  printf "${CLR_RED}%s${CLR_RST}\n" "${@}" >&2
  exec false
}

function warn {
  printf "${CLR_YEL}%s${CLR_RST}\n" "${@}" >&2
}

function log {
  printf "${CLR_GRN}%s${CLR_RST}\n" "${@}"
}

if [[ ! -f "${YAML_SH_PATH}" ]]; then
  ((UID == 0)) && die "yaml.sh missing: run as a normal user to resolve"

  warn 'yaml.sh missing: downloading from kitsh...'
  command -v curl &> /dev/null || die "curl is required to download yaml.sh"
  curl -fsSL "${KITSH_YAML_SH}" -o "${YAML_SH_PATH}" || die "Failed to download yaml.sh"
fi

source "${YAML_SH_PATH}" || die 'Unable to load yaml.sh'

function print---mirkop-tint {
cat <<'EOF'
function --mirkop-tint {
  local hex_str="${2//[^a-zA-Z0-9]/}"
  printf -v hex_str '%06x' "$((64#${hex_str:-root} & MIRKOP_TINT_MASK))"

  local -i r g b
  r=0x${hex_str:0:2}
  g=0x${hex_str:2:2}
  b=0x${hex_str:4:2}

  local -i br=r bg=g bb=b
  local luminance=$((2126 * br + 7152 * bg + 722 * bb))
  while ((luminance < 1000000)); do
    ((br = br < 255 ? br + 60 : 255))
    ((bg = bg < 255 ? bg + 60 : 255))
    ((bb = bb < 255 ? bb + 60 : 255))
    luminance=$((2126 * br + 7152 * bg + 722 * bb))
  done
  ((br = br < 255 ? br : 255))
  ((bg = bg < 255 ? bg : 255))
  ((bb = bb < 255 ? bb : 255))
  printf -v "${1}[0]" '%d;%d;%d' ${br} ${bg} ${bb}

  luminance=$((2126 * r + 7152 * g + 722 * b))
  while ((luminance > 400000)); do
    ((r = r > 60 ? r - 60 : 0))
    ((g = g > 60 ? g - 60 : 0))
    ((b = b > 60 ? b - 60 : 0))
    luminance=$((2126 * r + 7152 * g + 722 * b))
  done

  printf -v "${1}[1]" '%d;%d;%d' ${r} ${g} ${b}
}
EOF
}

function print---mirkop-trunc-pwd {
cat <<'EOF'
function --mirkop-trunc-pwd {
  [[ "${MIRKOP_LAST_PWDF}" == "${PWD}" ]] && return
  MIRKOP_LAST_PWDT='\w'
  MIRKOP_LAST_PWDT="${MIRKOP_LAST_PWDT@P}"
  if [[ "${MIRKOP_LAST_PWDT}" != '/' ]]; then
    MIRKOP_LAST_PWDT="${MIRKOP_LAST_PWDT//\/*([!\/])?(\/)/\/&\/}"
    MIRKOP_LAST_PWDT="${MIRKOP_LAST_PWDT//\/\/?(...|.?|?)/\/&\/\/}"
    MIRKOP_LAST_PWDT="${MIRKOP_LAST_PWDT//\/\/\/\/\//\/}"
    MIRKOP_LAST_PWDT="${MIRKOP_LAST_PWDT//\/\/*([!\/])\/\/\//\/}"
    MIRKOP_LAST_PWDT="${MIRKOP_LAST_PWDT//\/\//}"
    MIRKOP_LAST_PWDT="${MIRKOP_LAST_PWDT%/}"
  fi
}
EOF
}

function print---mirkop-find-markers {
cat <<'EOF'
function --mirkop-find-markers {
  local __cwd="${PWD}" m
  while :; do
    for m in "${@}"; do
      if [[ -e "${__cwd}/${m}" ]]; then
        found="${__cwd}/${m}"
        return 0
      fi
    done

    [[ -z "${__cwd}" ]] && break
    __cwd=${__cwd%/*}
  done
  return 1
}
EOF
}

function print---mirkop-timeit-string {
cat <<'EOF'
function --mirkop-timeit-string {
  local start="${1:?missing start time}"
  local end="${2:?missing end time}"

  local start_s=${start%.*}
  local start_us=${start#*.} # `##*.*(0)` to remove line below
  start_us=${start_us#"${start_us%%[!0]*}"}

  local end_s=${end%.*}
  local end_us=${end#*.}
  end_us=${end_us#"${end_us%%[!0]*}"}

  local diff_s=$((end_s - start_s))
  local diff_us=$((diff_s > 0 ? (1000000 + end_us) - start_us : end_us - start_us))
  ((diff_s > 0 && (diff_us >= 1000000 ? diff_us %= 1000000 : diff_s--)))

  local h=$((diff_s / 3600))
  local m=$(((diff_s % 3600) / 60))
  local s=$((diff_s % 60))
  local ms=$((diff_us / 1000))
  local us=$((diff_us % 1000))

  local parts=()
  ((h > 0)) && parts+=("${h}h")
  ((m > 0)) && parts+=("${m}m")
  ((s > 0)) && parts+=("${s}s")
  ((ms > 0 && h == 0)) && parts+=("${ms}ms")
  ((us > 0 && h == 0 && ${#parts[@]} < 3)) && parts+=("${us}us")
  local IFS=''
  MIRKOP_CMD_TOOK="${parts[*]}"
}
EOF
}

function print---mirkop-git-info {
cat <<'EOF'
function --mirkop-git-info {
  local branch ahead behind untracked changed conflicted stashed
  read -r branch < <(git branch --show-current 2> /dev/null)
  MIRKOP_GIT_INFO=(['branch']="${branch}")

  read -r 'MIRKOP_GIT_INFO[modified]' _ _ 'MIRKOP_GIT_INFO[inserted]' _ 'MIRKOP_GIT_INFO[deleted]' _ < <(git diff --shortstat 2> /dev/null)
  read -r ahead behind < <(git rev-list --left-right --count HEAD...@{upstream} 2> /dev/null)

  IFS=$'\n' read -d '' -ra untracked < <(git ls-files --other --exclude-standard 2> /dev/null)
  IFS=$'\n' read -d '' -ra changed < <(git status --porcelain=v1 2> /dev/null)
  IFS=$'\n' read -d '' -ra conflicted < <(git diff --name-only --diff-filter=U)
  IFS=$'\n' read -d '' -ra stashed < <(git stash list)

  MIRKOP_GIT_INFO[ahead]="${ahead:-0}"
  MIRKOP_GIT_INFO[behind]="${behind:-0}"
  MIRKOP_GIT_INFO[untracked]="${#untracked[@]}"
  MIRKOP_GIT_INFO[changed]="${#changed[@]}"
  MIRKOP_GIT_INFO[conflicted]="${#conflicted[@]}"
  MIRKOP_GIT_INFO[stashed]="${#stashed[@]}"
  MIRKOP_GIT_INFO[staged]="$((MIRKOP_GIT_INFO[changed] - MIRKOP_GIT_INFO[modified]))"
  MIRKOP_GIT_INFO[untracked_dirs]=0

  if ((MIRKOP_GIT_INFO[untracked] > 0)); then
    IFS=$'\n' read -d '' -ra untracked < <(dirname -- "${untracked[@]}" 2> /dev/null | sort -u)
    MIRKOP_GIT_INFO[untracked_dirs]="${#untracked[@]}"
  fi
}
EOF
}

function print---mirkop-join-list-module {
cat <<'EOF'
function --mirkop-join-list-module {
  local mint="${1}"
  local -a items=()
  local -i item_count=0 i=0
  local mn
  for ((i = 0; i < fcount; i++)); do
    [[ -n "${fields[i]}" ]] && items[item_count++]="${fields[i]}"
  done

  ((item_count == 0)) && return 1

  if ((mint & 1)); then
    local joint_str="${2}"
    MIRKOP_RETURNED="${items[0]}"
    for mn in "${items[@]:1}"; do
      MIRKOP_RETURNED+="${joint_str}${mn}"
    done
    ((content_len += item_count > 1 ? (item_count - 1) * ${#joint_str} : 0))
  else
    ((content_len += item_count > 1 ? item_count - 1 : 0))
    local IFS=' '
    MIRKOP_RETURNED="${items[*]}"
  fi

  if ((mint & 2)); then
    MIRKOP_RETURNED+="${3}"
    ((content_len += "${#3}"))
  fi
  if ((mint & 4)); then
    MIRKOP_RETURNED="${4}${MIRKOP_RETURNED}"
    ((content_len += "${#4}"))
  fi
}
EOF
}

function print-timeit {
cat <<'EOF'
function timeit (
  local -i col
  local -i i max=1

  if [[ "${1}" == +([0-9]) ]]; then
    max=${1}
    shift
  elif [[ "${1}" == '--' ]]; then
    shift
  fi

  if ((max > 1)); then
    local start="${EPOCHREALTIME}"
    for ((i=0; i < max; i++)); do
      "${@}" &> /dev/null
    done
    local end="${EPOCHREALTIME}"
  else
    local start="${EPOCHREALTIME}"
    "${@}"
    local end="${EPOCHREALTIME}"
  fi

  local start_s=${start%.*}
  local start_us=${start#*.}
  start_us=${start_us#"${start_us%%[!0]*}"}

  local end_s=${end%.*}
  local end_us=${end#*.}
  end_us=${end_us#"${end_us%%[!0]*}"}

  local diff_s=$((end_s - start_s))
  local diff_us=$((diff_s > 0 ? (1000000 + end_us) - start_us : end_us - start_us))
  ((diff_s > 0 && (diff_us >= 1000000 ? diff_us %= 1000000 : diff_s--)))

  local h=$((diff_s / 3600))
  local m=$(((diff_s % 3600) / 60))
  local s=$((diff_s % 60))
  local ms=$((diff_us / 1000))
  local us=$((diff_us % 1000))

  local times=()
  ((h > 0)) && times+=("${h}h")
  ((m > 0)) && times+=("${m}m")
  ((s > 0)) && times+=("${s}s")
  ((ms > 0 && h == 0)) && times+=("${ms}ms")
  ((us > 0 && h == 0 && ${#times[@]} < 3)) && times+=("${us}us")

  if ((max == 1)); then
    IFS='[;' read -p $'\e[6n' -d R -rs _ _ col
    ((col > 1)) && printf '\x1b[38;5;242m⏎\x1b[0m\n'
    local IFS=''
    printf '\x1b[38;5;249mtook %s\x1b[0m\n' "${times[*]}"
    return
  fi

  local avg_us=$(((diff_s * 1000000 + diff_us) / max))

  local h=$((avg_us / 3600000000))
  local m=$(((avg_us % 3600000000) / 60000000))
  local s=$(((avg_us % 60000000) / 1000000))
  local ms=$(((avg_us % 1000000) / 1000))
  local us=$((avg_us % 1000))

  local time_avrg=()
  ((h > 0)) && time_avrg+=("${h}h")
  ((m > 0)) && time_avrg+=("${m}m")
  ((s > 0)) && time_avrg+=("${s}s")
  ((ms > 0 && h == 0)) && time_avrg+=("${ms}ms")
  ((us > 0 && h == 0 && ${#time_avrg[@]} < 3)) && time_avrg+=("${us}us")

  local IFS=''
  printf '\x1b[38;5;249mtook    %s\naverage %s\x1b[0m\n' "${times[*]}" "${time_avrg[*]}"
)
EOF
}

function print-tint {
cat <<'EOF'
function --mirkop-fnv-1a-hash() {
  local LC_ALL=C str="${2}"
  local -i h=0xcbf29ce484222325 prime=0x100000001b3 i n
  for (( i = 0; i < ${#str}; i++ )); do
    printf -v n '%d' "'${str:i:1}"
    h=$(((h ^ (n & 0xFF)) * prime))
  done
  printf -v "${1}" '0x%016x' "${h}"
}

function tint {
  local new_mask=''
  local -i looping=0
  local -i set_mask=0

  if [[ "${1}" == '--set' ]]; then
    set_mask=1
    shift 1
  elif [[ "${1}" == '--loop' ]]; then
    new_mask="${SRANDOM}${SRANDOM}${SRANDOM}${SRANDOM}${MIRKOP_TINT_MASK}000000000000"
    new_mask="${MIRKOP_TINT_MASK:0:16}"
    looping=1
    shift 1
  elif [[ "${1}" == '--' ]]; then
    shift 1
  fi
  if [[ "${1}" =~ ^0x[A-Fa-f0-9]+$ || "${1}" =~ ^-?[0-9]+$ ]]; then
    new_mask="${1}"
  elif [[ -n "${1}" ]]; then
    --mirkop-fnv-1a-hash new_mask "${*}"
  fi

  ((set_mask)) && MIRKOP_TINT_MASK="${new_mask:-${MIRKOP_TINT_MASK}}"
  (
    MIRKOP_TINT_MASK="${new_mask:-${MIRKOP_TINT_MASK}}"
    local j=0 d='' path color
    local dummy line fullpath

    local -a paths=("  ${HOME}") lines=() entries=()
    read -r 'line[0]' < <(stat -c '%A\t%U\n' ~)
    while IFS=$'\t' read -r path line; do
      paths+=("${path}")
      lines+=("${line}")
    done < <(
      {
        find ~ -maxdepth 1 -mindepth 1 -type d -not -name '.*' -printf '  %p\t%M\t%u\n'
        find ~ -maxdepth 1 -mindepth 1 -type f -not -name '.*' -printf '  %p\t%M\t%u\n'
      } | LC_ALL=C sort -k1 | head -n 25
    )
    local total_entries="${#lines[@]}"
    mapfile -t dummy < <(tr -dc 'a-zA-Z0-9' < /dev/urandom | head -c 9216 | sed 's/\(.\{1,16\}\)/\1\n/g;s/\n$//')

    while true; do
      j=-1
      while ((++j < total_entries)); do
        --mirkop-tint color "${paths[j]}"
        printf -v 'entries[j]' '\x1b[38;2;%sm%s %s' "${color[0]}" "${lines[j]}" "${paths[j]}"
      done

      j=0
      for d in "${dummy[@]}"; do
        # ((cidx = ((i++ % 12) + 1 > 6) ^ (j % 12 > 5) ? 1 : 0))
        ((cidx = ((i++ % 24) + 1 > 12) ^ (j > 11) ? 0 : 1))
        --mirkop-tint color "${d}"
        printf '\x1b[48;2;%sm  \x1b[0m' "${color[cidx]}"
        ((i % 24 == 0)) && printf ' %s\x1b[0m\n' "${entries[j++]}"
      done

      printf '\x1b[48;2;255;255;255m\x1b[38;2;18;18;28mmask: 0x%-40x\x1b[0m %s\n' \
        "${MIRKOP_TINT_MASK}" "${entries[j]}"
      ((looping)) || break
      MIRKOP_TINT_MASK="${SRANDOM}${SRANDOM}${SRANDOM}${SRANDOM}${MIRKOP_TINT_MASK}"
      MIRKOP_TINT_MASK="${MIRKOP_TINT_MASK:0:16}"
    done
  )
}
EOF
}

function print-mls {
cat <<'EOF'
function mls (
  local -i cidx=0 long=0 icons=1 inline=1 basename=1 hide_dot=1
  local t='' targets=()

  if [[ "${1}" == '-'* ]]; then
    local i=0 l="${#1}" c=''
    while ((++i < l)); do
      c="${1:i:1}"
      case "${c}" in
        f) basename=0 ;;
        i) icons=0 ;;
        a) hide_dot=0 ;;
        l) long=1 ;;
        d) cidx=1 ;;
        1) inline=0 ;;
        *)
          printf 'Unknown flag "%s"\n' "${c}" >&2
          exit 1
          ;;
      esac
    done
    shift
  fi
  ((${#} > 0)) && targets=("${@}") || targets=('.')

  for i in "${!targets[@]}"; do
    read -r t < <(realpath -eL "${targets[i]}") || t=''
    if [[ ! -d "${t}" ]]; then
      printf 'Not a directory: %s\n' "${targets[i]}" >&2
      return 1
    fi
    targets[i]="${t}"
  done

  local total_dirs="${#targets[@]}"
  local find_args=(-maxdepth 1 -mindepth 1)
  ((hide_dot)) && find_args+=(-not -name '.*')

  if ((inline && !long)); then
    read -r _ cols < <(stty size)
    function print {
      shift 1
      local items=("${@}")
      local count="${#items[@]}"
      local maxl=0
      local e
      for ((e = 1; e < count; e+=2)); do
        ((${#items[e]} > maxl && (maxl = ${#items[e]})))
      done
      local idl=$((maxl + 3))
      local iil=$((cols / idl))
      local lines=()
      local lct=$(((count / iil) - 1))
      local lri=$((count % iil))
      local ln=0
      local i=0
      local c=1
      while ((i < count)); do
        printf -v item "%s%-${idl}s" "${items[i]}" "${items[i+1]}"
        lines[ln]="${lines[ln]}${item}"
        ((i+=2))
        if ((ln == lct)); then
          if ((lri > 0)); then
            ((ln++))
            printf -v item "%s%-${idl}s" "${items[i]}" "${items[i+1]}"
            lines[ln]="${lines[ln]}${item}"
            ((lri--))
            ((i+=2))
          fi
          ((c++))
          ln=0
          ((c > iil)) && break
        else
          ((ln++))
        fi
      done
      ((count % 2 != 0)) && lines+=('')
      printf '%s\n' "${lines[@]}"
    }
  else
    function print { printf "${@}"; }
  fi

  icond='  '
  iconf='  '
  ((!icons)) && icond='' iconf=''
  for ((i = 0; i < total_dirs; i++)); do
    t="${targets[i]}"
    local -a entries=()
    local line path color

    while IFS=$'\t' read -r path line; do
      --mirkop-tint color "${path}"
      ((basename)) && path="${path##*/}"
      entries+=($'\x1b'"[38;2;${color[cidx]}m" "${icond}${path}")
      ((long)) && printf -v 'entries[-1]' '%s %s\x1b[0m' "${line}" "${icond}${path}"
    done < <(find "${t}" "${find_args[@]}" -type d -printf '%p\t%M %u\t%TY %Tb %Td %TH:%TM\n' 2>/dev/null | LC_ALL=C sort -k1)

    while IFS=$'\t' read -r path line; do
      --mirkop-tint color "${path}"
      ((basename)) && path="${path##*/}"
      entries+=($'\x1b'"[38;2;${color[cidx]}m" "${iconf}${path}")
      ((long)) && printf -v 'entries[-1]' '%s %s\x1b[0m' "${line}" "${iconf}${path}"
    done < <(find "${t}" "${find_args[@]}" '!' -type d -printf '%p\t%M %u\t%TY %Tb %Td %TH:%TM\n' 2>/dev/null | LC_ALL=C sort -k1)

    if ((total_dirs > 1)); then
      --mirkop-tint color "${targets[i]}"
      printf '\x1b[38;2;%sm%s\x1b[0m:\n' "${color}" "${targets[i]}"
      ((i < total_dirs - 1)) && entries+=('')
    fi
    print '%s%s\x1b[0m\n' "${entries[@]}"
  done
)
EOF
}

function --mirkop-fnv-1a-hash {
  local LC_ALL=C str="${2}"
  local -i h=0xcbf29ce484222325 prime=0x100000001b3 i n
  for (( i = 0; i < ${#str}; i++ )); do
    printf -v n '%d' "'${str:i:1}"
    h=$(((h ^ (n & 0xFF)) * prime))
  done
  printf -v "${1}" '0x%016x' "${h}"
}

function mirkop-load-config {
  command -v yaml::load &> /dev/null || return
  [[ -f "${1:?missing config path}" ]] || return
  local k

  yaml::load __ynroot "${1}"
  for k in 'prompt' 'styles' 'modules'; do
    yaml::ensure map ".${k}" __ynroot
    local -n "${k}"="${__ynroot["${k}"]}"
  done

  for k in "${!styles[@]}"; do
    mirkop-style-from-map "${styles["${k}"]}" "MIRKOP_STYLES[${k}]"
  done

  for k in "${!modules[@]}"; do
    if yaml::is map "${modules["${k}"]}"; then
      MIRKOP_MODULES["${k}"]="${modules["${k}"]}"
    fi
  done

  [[ "${prompt[space_cmd_ignore]}" == 'true' ]] && MIRKOP_CMD_IGNORE=1

  if [[ "${prompt[tint]}" =~ ^0x[A-Fa-f0-9]+$ || "${prompt[tint]}" =~ ^[0-9]+$ ]]; then
    MIRKOP_TINT_MASK="${prompt[tint]}"
  elif [[ "${prompt[tint]:-null}" != 'null' ]]; then
    --mirkop-fnv-1a-hash MIRKOP_TINT_MASK "${prompt[tint]}"
  fi

  local char
  if yaml::is map "${prompt[indicator]}"; then
    local -n pm="${prompt[indicator]}"
    local root_char="${pm[root]}"
    local def_char="${pm[default]}"
  fi
  ((UID == 0)) && char="${root_char:-#}" || char="${def_char:-$}"
  local char_len=$((${#char} + 1))

  [[ "${prompt[left]:-null}" == 'null' ]] && exit 33

  MIRKOP_PS1="${prompt[left]}"
  mirkop-format-fields-ps MIRKOP_PS1 MIRKOP_PS1_MODS
  MIRKOP_PS1+="${char} "

  if [[ "${prompt[right]:-null}" != 'null' ]]; then
    MIRKOP_PSR="${prompt[right]}"
    mirkop-format-fields MIRKOP_PSR MIRKOP_PSR_MODS MIRKOP_PSR_FLEN
    MIRKOP_HAS_PSR=$(((MIRKOP_PSR_FLEN + ${#MIRKOP_PSR_MODS[@]}) > 0))
  fi

  if [[ "${prompt[continuation]:-null}" != 'null' ]]; then
    MIRKOP_PS2="${prompt[continuation]}"
    mirkop-format-fields-ps MIRKOP_PS2 MIRKOP_PS2_MODS
    MIRKOP_PS2+="${char} "
    ((MIRKOP_PS2_FLEN += char_len))
    MIRKOP_HAS_PS2=$(((MIRKOP_PS2_FLEN + ${#MIRKOP_PS2_MODS[@]}) > 0))
  fi

  if yaml::is map "${prompt[transient]}"; then
    local -n transient_p="${prompt[transient]}"

    if [[ "${transient_p[left]:-null}" != 'null' ]]; then
      MIRKOP_PST="${transient_p[left]}"
      mirkop-format-fields MIRKOP_PST MIRKOP_PST_MODS MIRKOP_PST_FLEN
      MIRKOP_HAS_PST=$(((MIRKOP_PST_FLEN + ${#MIRKOP_PST_MODS[@]}) > 0))
    fi

    if [[ "${transient_p[right]:-null}" != 'null' ]]; then
      MIRKOP_PSH="${transient_p[right]}"
      mirkop-format-fields MIRKOP_PSH MIRKOP_PSH_MODS MIRKOP_PSH_FLEN
      MIRKOP_HAS_PSH=$(((MIRKOP_PSH_FLEN + ${#MIRKOP_PSH_MODS[@]}) > 0))
    fi

    if ((MIRKOP_HAS_PST)); then
      if [[ "${transient_p[command_style]:-null}" != 'null' ]]; then
        MIRKOP_PST_FMT+="${char} ${MIRKOP_STYLES["${transient_p[command_style]}"]}"$'%s\x1b[0m'
      else
        MIRKOP_PST_FMT+="${char} %s"
      fi
      ((MIRKOP_PST_FLEN += char_len))
      ((!MIRKOP_HAS_PSH)) && MIRKOP_PST_FMT+=$'\n'
    elif ((MIRKOP_HAS_PSH)); then
      MIRKOP_PSH_FMT='\x1b[A\x1b[%dC%s\n'
    fi
  fi
}

function mirkop-style-from-map {
  yaml::is map "${1:?missing map}" || return
  local -n map="${1}"
  local out="${2:?missing out var}"

  local codes=()
  local code s r g b w

  local fg="${map[fg]:-}"
  case "${fg}" in
    ch:light) codes+=('38;2;${MIRKOP_PWD_TINT[0]}') ;;
    ch:dark) codes+=('38;2;${MIRKOP_PWD_TINT[1]}') ;;
    *)
      if [[ ${fg} =~ ^#([A-Fa-f0-9]{6})$ ]]; then
        s="${BASH_REMATCH[1]}"
        r=$((16#${s:0:2}))
        g=$((16#${s:2:2}))
        b=$((16#${s:4:2}))
        codes+=("38;2;${r};${g};${b}")
      fi
    ;;
  esac

  local bg="${map[bg]:-}"
  case "${bg}" in
    ch:light) codes+=('48;2;${MIRKOP_PWD_TINT[0]}') ;;
    ch:dark) codes+=('48;2;${MIRKOP_PWD_TINT[1]}') ;;
    *)
      if [[ ${bg} =~ ^#([A-Fa-f0-9]{6})$ ]]; then
        s="${BASH_REMATCH[1]}"
        r=$((16#${s:0:2}))
        g=$((16#${s:2:2}))
        b=$((16#${s:4:2}))
        codes+=("48;2;${r};${g};${b}")
      fi
    ;;
  esac

  local attr="${map[attr]:-}"
  local -A seen=()

  for w in ${attr}; do
    case ${w} in
      bold | bright) code=1 ;;
      dim | faint) code=2 ;;
      italic) code=3 ;;
      underline) code=4 ;;
      blink) code=5 ;;
      reverse) code=7 ;;
      strike | strikethrough) code=9 ;;
      *) continue ;;
    esac
    [[ -v "seen[${code}]" ]] && continue
    seen["${code}"]=1
    codes+=("${code}")
  done

  ((${#codes[@]} > 0)) && printf -v "${out}" '\x1b[%sm' "${codes[@]}" || printf -v "${out}" ''
}

function mirkop-format-fields {
  local -n __n_fields="${2:?missing out var}"
  local __mcounter __mmatch style __n_format
  local __iter_fmt="${!1}"
  local __norm_len="${#__iter_fmt}"
  __iter_fmt="${__iter_fmt//%/%%}"
  __iter_fmt="${__iter_fmt//\"/\\\"}"
  __norm_len="$((${#__iter_fmt} - __norm_len))"
  __n_fields=()

  while [[ "${__iter_fmt}" =~ ${MIRKOP_FIELD_REGEX} ]]; do
    __mmatch="${BASH_REMATCH[1]}"
    __n_format+="${__iter_fmt%%"${BASH_REMATCH[0]}"*}"
    __iter_fmt="${__iter_fmt#*"${BASH_REMATCH[0]}"}"

    case "${__mmatch}" in
    '{'*|*'}') __n_format+="${__mmatch}" ;;
    '&') __n_format+=$'\x1b[0m'; ((__norm_len += 4)) ;;
    '&'*)
      style="${MIRKOP_STYLES["${__mmatch:1}"]}"
      if [[ -n "${style}" ]]; then
        [[ "${style}" =~ \$\{MIRKOP_PWD_TINT\[[01]\]\} ]] && FUNCTIONS_TO_INCLUDE['--mirkop-tint']=1
        __n_format+="${style}"
        ((__norm_len += ${#style}))
      fi
    ;;
    *)
      __n_fields+=("${__mmatch:-$((__mcounter++))}")
      __n_format+='%s'
      ;;
    esac
  done
  printf -v "${1}" '%s%s' "${__n_format}" "${__iter_fmt}"
  printf -v "${3}" '%d' "$((${#__n_format} + ${#__iter_fmt} - (${#__n_fields[@]} * 2) - __norm_len))"
  return 0
}

function mirkop-format-fields-ps {
  local -n __n_fields="${2:?missing out var}"
  local __mcounter __mmatch style __n_format
  local __iter_fmt="${!1//%/%%}"
  __iter_fmt="${__iter_fmt//\"/\\\"}"
  __n_fields=()

  while [[ "${__iter_fmt}" =~ ${MIRKOP_FIELD_REGEX} ]]; do
    __mmatch="${BASH_REMATCH[1]}"
    __n_format+="${__iter_fmt%%"${BASH_REMATCH[0]}"*}"
    __iter_fmt="${__iter_fmt#*"${BASH_REMATCH[0]}"}"

    case "${__mmatch}" in
    '{'*|*'}') __n_format+="${__mmatch}" ;;
    '&') __n_format+=$'\[\x1b[0m\]' ;;
    '&'*)
      style="${MIRKOP_STYLES["${__mmatch:1}"]}"
      if [[ -n "${style}" ]]; then
        [[ "${style}" =~ \$\{MIRKOP_PWD_TINT\[[01]\]\} ]] && FUNCTIONS_TO_INCLUDE['--mirkop-tint']=1
        __n_format+="\\[${style}\\]"
      fi
    ;;
    *)
      __n_fields+=("${__mmatch:-$((__mcounter++))}")
      __n_format+='%s'
      ;;
    esac
  done
  printf -v "${1}" '%s%s' "${__n_format}" "${__iter_fmt}"
  return 0
}

declare -A POWER_SUPPLY_KEYS=(
  [name]='POWER_SUPPLY_NAME'
  [type]='POWER_SUPPLY_TYPE'
  [status]='POWER_SUPPLY_STATUS'
  [present]='POWER_SUPPLY_PRESENT'
  [technology]='POWER_SUPPLY_TECHNOLOGY'
  [cycle_count]='POWER_SUPPLY_CYCLE_COUNT'
  [voltage_min_design]='POWER_SUPPLY_VOLTAGE_MIN_DESIGN'
  [voltage_now]='POWER_SUPPLY_VOLTAGE_NOW'
  [current_now]='POWER_SUPPLY_CURRENT_NOW'
  [charge_full_design]='POWER_SUPPLY_CHARGE_FULL_DESIGN'
  [charge_full]='POWER_SUPPLY_CHARGE_FULL'
  [charge_now]='POWER_SUPPLY_CHARGE_NOW'
  [capacity]='POWER_SUPPLY_CAPACITY'
  [capacity_level]='POWER_SUPPLY_CAPACITY_LEVEL'
  [model_name]='POWER_SUPPLY_MODEL_NAME'
  [manufacturer]='POWER_SUPPLY_MANUFACTURER'
  [serial_number]='POWER_SUPPLY_SERIAL_NUMBER'
)
declare -A GIT_INFO_KEYS=(
  [staged]='MIRKOP_GIT_INFO[staged]'
  [behind]='MIRKOP_GIT_INFO[behind]'
  [untracked_dirs]='MIRKOP_GIT_INFO[untracked_dirs]'
  [deleted]='MIRKOP_GIT_INFO[deleted]'
  [modified]='MIRKOP_GIT_INFO[modified]'
  [branch]='MIRKOP_GIT_INFO[branch]'
  [inserted]='MIRKOP_GIT_INFO[inserted]'
  [untracked]='MIRKOP_GIT_INFO[untracked]'
  [ahead]='MIRKOP_GIT_INFO[ahead]'
  [changed]='MIRKOP_GIT_INFO[changed]'
  [stashed]='MIRKOP_GIT_INFO[stashed]'
  [conflicted]='MIRKOP_GIT_INFO[conflicted]'
)

declare -a MODULES_TO_MAKE=()
declare -a MODULES_TO_MAKE_PS=()
declare -A DONE_MODULES=()
declare -A FUNCTIONS_TO_INCLUDE=()
declare -a CACHE_NAMES_TTL=()

function make-fields-content {
  local missing_inner_fields=1
  local mfname="${1}"
  local psformat="$((${2} == 1))"
  local breaker=''
  ((${3} > 0)) && printf -v breaker '; ((++filled >= %s)) && break ' "${3}"
  local -i i=-1
  shift 3
  local rfield field kname vname target is_opt_val has_opt_data opt_data innerfmt innerfld innerlen j fill
  for ((j = 1; j <= ${#}; j++)); do
    ((i++))
    rfield="${!j}"
    field="${rfield#\?}"
    if ((is_opt_val = ${#rfield} != ${#field}, is_opt_val)); then
      opt_data="${field#*:}"
      ((has_opt_data = ${#opt_data} != ${#field}, has_opt_data)) \
        && field="${field%":${opt_data}"}" || opt_data=''
    fi
    ((is_opt_val && has_opt_data)) && fill="${opt_data@Q}" || fill=''
    vname="${field#*.}"
    kname="${field%."${vname}"}"
    ((${#} > 1)) && target="${mfname}[${i}]" || target="${mfname}"
    case "${kname}" in
      '$'*)
        local exp_it="${rfield#\?}"
        exp_it="${exp_it#\$}"
        [[ -z "${exp_it}" ]] && die "Missing bash expansion, in ${mod_name:-<unknown>} module"$'\n'"Faulty placeholder: {${rfield}}"
        ((${#} > 1)) \
          && printf '  %s+=("${%s}")\n' "${mfname}" "${exp_it}" \
          || printf '  %s="${%s}"\n' "${target}" "${exp_it}"
        ;;
      '!'*)
        [[ -z "${kname:1}" ]] && die "Missing module name, in ${mod_name:-<unknown>} module"$'\n'"Faulty placeholder: {${rfield}}"
        if ((psformat)); then
          MODULES_TO_MAKE_PS+=("${kname:1}")
          kname="${kname:1}-ps"
        else
          kname="${kname:1}"
          MODULES_TO_MAKE+=("${kname}")
        fi
        printf '  --mirkop-module-%s && { %s="${MIRKOP_RETURNED}"%s;} || %s=""\n' "${kname}" "${target}" "${breaker}" "${target}"
        continue
        ;;
      'battery')
        if [[ "${vname}" != 'icon' ]]; then
          [[ "${POWER_SUPPLY_KEYS["${vname}"]:-???}" == '???' ]] && die "Unknown field 'battery.${vname}', in ${mod_name:-<unknown>} module"$'\n'"Faulty placeholder: {${rfield}}"
          printf '  %s="${%s}"\n' "${target}" "${POWER_SUPPLY_KEYS["${vname}"]}"
        else
          printf "  declare -a battery_icons=('󰂎' '󰁺' '󰁻' '󰁼' '󰁽' '󰁾' '󰁿' '󰂀' '󰂁' '󰂂' '󰁹')\n"
          printf '  if [[ "${POWER_SUPPLY_STATUS}" == "Charging" ]]; then\n'
          printf '    %s=%s\n  else\n' "${target}" "''"
          printf '    %s="${battery_icons[POWER_SUPPLY_CAPACITY / 10]}"\n  fi\n' "${target}"
        fi
        ;;
      'git')
        FUNCTIONS_TO_INCLUDE['--mirkop-find-markers']=1
        [[ "${GIT_INFO_KEYS["${vname}"]:-???}" == '???' ]] && die "Unknown field 'git.${vname}', in ${mod_name:-<unknown>} module"$'\n'"Faulty placeholder: {${rfield}}"
        if ((is_opt_val)) && [[ "${vname}" != 'branch' ]]; then
          printf '  if ((%s > 0)); then\n    %s=%s"${%s}"\n    ((content_len += ${#%s}))\n' \
            "${GIT_INFO_KEYS["${vname}"]}" "${target}" "${fill}" "${GIT_INFO_KEYS["${vname}"]}" "${target}"
          printf '  else\n    %s=""\n  fi\n' "${target}"
          continue
        else
          printf '  %s="${%s}"\n' "${target}" "${GIT_INFO_KEYS["${vname}"]}"
        fi
        ;;
      'env')
        FUNCTIONS_TO_INCLUDE['--mirkop-find-markers']=1
        printf '  %s="${%s[%q]}"\n' "${target}" "${em_cache_name}" "${vname}"
        ;;
      'jobs')
        if ((is_opt_val)); then
          printf '  : '\''\j'\''; : "${_@P}";\n'
          printf '  if ((_ > 0));then %s=%s"${_}"; ((content_len += ${#%s})); else %s=""; fi\n' \
            "${target}" "${fill}" "${target}" "${target}"
          continue
        else
          printf '  : '\''\j'\''; %s="${_@P}"\n' "${target}"
        fi
        ;;
      'status_code')
        if ((is_opt_val)); then
          printf '  if ((MIRKOP_LAST_STATUS > 0));then %s=%s"${MIRKOP_LAST_STATUS}"; ((content_len += ${#%s})); else %s="";fi\n' \
            "${target}" "${fill}" "${target}" "${target}"
          continue
        else
          printf '  %s="${MIRKOP_LAST_STATUS}"\n' "${target}"
        fi
        ;;
      'signal_name')
        local mmm=('if ((MIRKOP_LAST_STATUS > 128)); then')
        ((is_opt_val && has_opt_data)) && mmm+=("  ${target}=${fill}")
        mmm+=(
          '  case "$((MIRKOP_LAST_STATUS - 128))" in'
          "    1)  ${target}+='SIGHUP'  ;;"
          "    2)  ${target}+='SIGINT'  ;;"
          "    3)  ${target}+='SIGQUIT' ;;"
          "    4)  ${target}+='SIGILL'  ;;"
          "    6)  ${target}+='SIGABRT' ;;"
          "    8)  ${target}+='SIGFPE'  ;;"
          "    9)  ${target}+='SIGKILL' ;;"
          "    11) ${target}+='SIGSEGV' ;;"
          "    13) ${target}+='SIGPIPE' ;;"
          "    14) ${target}+='SIGALRM' ;;"
          "    15) ${target}+='SIGTERM' ;;"
          "    *)  ${target}+=\"SIG\$((MIRKOP_LAST_STATUS - 128))\" ;;"
          '  esac'
          "  ((content_len += \${#${target}}))"
          'else'
          "  ${target}=''"
          'fi'
        )
        printf '  %s\n' "${mmm[@]}"
        continue
        ;;
      'duration')
        FUNCTIONS_TO_INCLUDE['--mirkop-timeit-string']=1
        printf '  %s %s\n  %s="${MIRKOP_CMD_TOOK:---}"\n' \
          '[[ -n "${MIRKOP_CMD_TIME}" ]] &&' \
          '--mirkop-timeit-string "${MIRKOP_CMD_TIME}" "${MIRKOP_PS1_TIME}"' \
          "${target}"
        ;;
      'pwd')
        FUNCTIONS_TO_INCLUDE['--mirkop-trunc-pwd']=1
        case "${vname}" in
        'tilde') printf '  %s="${PWD/#"${HOME}"/\~}"\n' "${target}" ;;
        'trunc') printf '  --mirkop-trunc-pwd\n  %s="${MIRKOP_LAST_PWDT}"\n' "${target}" ;;
        *) printf '  %s="${PWD}"\n' "${target}" ;;
        esac
        ;;
      *)
        innerfmt="${rfield}"
        mirkop-format-fields innerfmt innerfld innerlen
        if ((${#innerfld[@]} > 0)); then
          if ((missing_inner_fields)); then
            printf '  declare -a inner_fields=()\n  declare -i inner_len="${content_len}"\n'
            missing_inner_fields=0
          fi

          make-fields-content inner_fields ${psformat} 0 "${innerfld[@]}"
          printf '  ((content_len - inner_len > 0)) && { printf -v '"'%s'"' %s "${inner_fields[@]}"; ((content_len += %d));} || %s=""\n' \
            "${target}" "${innerfmt@Q}" "${innerlen}" "${target}"
          printf '  inner_fields=()\n  inner_len="${content_len}"\n'
        else
          printf '  %s=%s\n  ((content_len += %d))\n' "${target}" "${rfield@Q}" "${innerlen}"
        fi
        continue
        ;;
    esac
    ((!psformat)) && printf '  ((content_len += ${#%s}))\n' "${target}"
  done
  return
}

function mirkop-make-module-fn {
  local psformat="$((${1:-0} == 1))"

  if ((psformat)); then
    local mod_name="${MODULES_TO_MAKE_PS[-1]}"
    unset 'MODULES_TO_MAKE_PS[-1]'
    [[ -z "${mod_name}" ]] && return 1
    [[ -n "${DONE_MODULES["${mod_name}-ps"]}" ]] && return
    DONE_MODULES["${mod_name}-ps"]=1
  else
    local mod_name="${MODULES_TO_MAKE[-1]}"
    unset 'MODULES_TO_MAKE[-1]'
    [[ -z "${mod_name}" ]] && return 1
    [[ -n "${DONE_MODULES["${mod_name}"]}" ]] && return
    DONE_MODULES["${mod_name}"]=1
  fi

  local -n cm="${MIRKOP_MODULES["${mod_name}"]}"
  local kind="${cm[kind]:-null}"
  local fmt_type=0 style='' found='' format=''
  local declare_style=0
  [[ -n "${cm[style]}" ]] && style="${MIRKOP_STYLES["${cm[style]}"]}"

  ((psformat)) && printf 'function --mirkop-module-%s-ps {\n' "${mod_name}" || printf 'function --mirkop-module-%s {\n' "${mod_name}"

  local -a lines=()
  case "${kind}" in
    battery)
      lines+=(
        'declare -- found'
        "if [[ ! -v 'POWER_SUPPLY_STATUS' ]]; then"
        '  printf -v found /sys/class/power_supply/BAT?/uevent'
        '  [[ -z "${found}" ]] && return 1'
        '  source "${found}"'
        'fi'
      )
      if [[ "${cm[style_prefix]:-null}" != 'null' ]]; then
        local s_prefix="${cm[style_prefix]}"
        lines[0]+=' style color'
        declare_style=1
        lines+=(
          'if [[ "${POWER_SUPPLY_STATUS}" == "Charging" ]]; then'
          "  style='${MIRKOP_STYLES["${s_prefix}charging"]}'"
          'else'
          '  case 1 in'
          "    \$((POWER_SUPPLY_CAPACITY <= 15))) style='${MIRKOP_STYLES["${s_prefix}critical"]}' ;;"
          "    \$((POWER_SUPPLY_CAPACITY <= 35))) style='${MIRKOP_STYLES["${s_prefix}low"]}' ;;"
          "    \$((POWER_SUPPLY_CAPACITY <= 60))) style='${MIRKOP_STYLES["${s_prefix}medium"]}' ;;"
          "    *)                                style='${MIRKOP_STYLES["${s_prefix}healthy"]}' ;;"
          '  esac'
          'fi'
          '[[ "${style}" =~ \$ ]] && eval "style=\"${style}\""'
        )
      fi
      ;;&
    env)
      local em_ttl="${cm[ttl]}"
      [[ "${em_ttl}" != +([0-9]) ]] && em_ttl=3600
      lines+=('declare -- found')
      local mfl=0
      yaml::type mfl "${cm[marker]}"
      case "${mfl}" in
        $YAML_STRING) lines+=("--mirkop-find-markers ${cm[marker]}") ;;
        $YAML_LIST)
          local -n markers="${cm[marker]}"
          lines+=("--mirkop-find-markers ${markers[*]}")
          ;;
      esac

      lines+=(
        '[[ -z "${found}" ]] && return 1'
        "if ((EPOCHSECONDS - MIRKOP_CACHE_TTL[${#CACHE_NAMES_TTL[@]}] > ${em_ttl})); then"
        "  MIRKOP_CACHE_TTL[${#CACHE_NAMES_TTL[@]}]=\"\${EPOCHSECONDS}\""
      )
      if [[ "${cm[exec]:-null}" != 'null' ]]; then
        local em_cache_name="MIRKOP_$((64#${mod_name//[![:alnum:]]}))"
        # -ps and normal will use same cache... ok I guess
        case "${cm[parse]}" in
          kv)
            lines+=(
              "  declare -- key val"
              "  while IFS=':= ' read -r key val; do"
              "    [[ -n \"\${key}\" ]] && ${em_cache_name}[\"\${key}\"]=\"\${val}\""
              "  done < <(bash -c ${cm[exec]@Q} _ \"\${found}\")"
            )
            CACHE_NAMES_TTL+=("-gA")
            ;;
          split)
            CACHE_NAMES_TTL+=("-ga")
            if [[ "${cm[delimiter]:-null}" != 'null' ]]; then
              lines+=("  IFS=\"${cm[delimiter]@E}\" read -ra ${em_cache_name} < <(bash -c ${cm[exec]@Q} _ \"\${found}\")")
            else
              lines+=("  read -ra ${em_cache_name} < <(bash -c ${cm[exec]@Q} _ \"\${found}\")")
            fi
            ;;
          *)
            CACHE_NAMES_TTL+=("-ga")
            lines+=(
              "  IFS=\$'\\n' read -d '' -ra ${em_cache_name} < <(bash -c ${cm[exec]@Q} _ \"\${found}\")"
            )
            ;;
        esac
        CACHE_NAMES_TTL[-1]+=" ${em_cache_name}"

        lines+=('fi' "((\${#${em_cache_name}[@]} == 0)) && return 1")
      else
        CACHE_NAMES_TTL+=('')
      fi
      ;;&
    git)
      FUNCTIONS_TO_INCLUDE['--mirkop-git-info']=1
      lines+=(
        'declare -- temp_name found'
        'command -v git &> /dev/null || return 1'
        '--mirkop-find-markers .git || return 1'

        'temp_name="${found//[![:alnum:]]/}${BASHPID}"'
        'temp_name=$((64#${temp_name}))'
        'if [[ "${found}/index" -nt "/tmp/mkgm-${temp_name}" ]]; then'
        '  : > "/tmp/mkgm-${temp_name}"'
        '  --mirkop-git-info'
        'fi'
      )
      ;;&
    *)
      if [[ "${kind}" == 'locality' ]]; then
        format="${cm["${MIRKOP_LOCALITY}"]}"
      else
        format="${cm[format]}"
      fi
    ;;
  esac

  [[ -z "${format}" ]] && return 1
  yaml::type fmt_type "${format}"
  local fmt_is_str=$((fmt_type == YAML_STRING))
  local format_len=0

  if ((${#lines[@]})); then
    printf '  %s\n' "${lines[@]}"
  fi

  case "${fmt_type}" in
    $YAML_STRING)
      local -a fields=()
      mirkop-format-fields format fields format_len
      ;;
    $YAML_LIST) local -n fields="${format}" ;;
    *) return 1 ;;
  esac
  local -i fcount="${#fields[@]}"

  if ((!declare_style)); then
    if [[ "${style}" =~ \$ ]]; then
      declare_style=1
      FUNCTIONS_TO_INCLUDE['--mirkop-tint']=1
      printf '  declare -- style="%b"\n' "${style}"
    fi
  fi

  local fld_itm='${fields[@]}' do_max=0
  if ((fcount > 1)); then
    printf '  %s\n' "${fcount@A}"
    printf '  declare -a fields=()\n\n'
    ((!fmt_is_str)) && [[ -v 'cm[max]' && "${cm[max]}" == *([0-9]) ]] && do_max="${cm[max]}"

    ((do_max > 0)) && printf '  declare -i filled=0\n  while ((filled <= %d)); do\n' "${do_max}"
    make-fields-content 'fields' "${psformat}" "${do_max}" "${fields[@]}"
    ((do_max > 0)) && printf '  break\n  done\n'
  elif ((fcount != 0)); then
    printf '  declare -- out_str\n'
    make-fields-content 'out_str' "${psformat}" 0 "${fields[0]}"
    fld_itm='${out_str}'
  else
    format_len="${#format}"
    fld_itm='${out_str}'
  fi

  case "${fmt_type}" in
    $YAML_STRING)
      if [[ "${kind}" == 'date' ]]; then
        format="${format//%%/%}"
        format="${format//%s/%%s}"
        local mnfmt="${format//$'\x1b'\[*([!m])m/}"
        local esqlen=$((${#format} - ${#mnfmt}))
        printf '  # raw format: "%s", len: %d (%d -> %d)\n  # FIXME: %%s will not work\n' \
          "${mnfmt}" "$((${#format} - esqlen))" ${#format} "${#mnfmt}"
        printf '  declare -- format\n  printf -v format "%%(%s)T" -1\n' "${format}"
        ((!psformat)) && printf '  ((content_len += ${#format} - %d))\n' "${esqlen}"
        format='${format}'
      else
        ((format_len > 0 && !psformat)) && printf '  ((content_len += %d))\n' "${format_len}"
      fi
      if ((declare_style)); then
        if ((psformat)); then
        ((fcount == 0)) \
          && printf '  printf -v MIRKOP_RETURNED "\[${style}\]%s\[\x1b[0m\]"\n' "${format}" \
          || printf '  printf -v MIRKOP_RETURNED "\[${style}\]%s\[\x1b[0m\]" "%s"\n' "${format}" "${fld_itm}"
        else
        ((fcount == 0)) \
          && printf '  printf -v MIRKOP_RETURNED "${style}%s\x1b[0m"\n' "${format}" \
          || printf '  printf -v MIRKOP_RETURNED "${style}%s\x1b[0m" "%s"\n' "${format}" "${fld_itm}"
        fi
      else
        local freset=$'\x1b[0m'
        if ((psformat)); then
          style="\[${style}\]"
          freset="\[${freset}\]"
        else
          freset="${freset}"
        fi
        if [[ "${kind}" == 'date' ]]; then
          if [[ -n "${style}" ]]; then
          # ((psformat)) && style="\[${style}\]"
          ((fcount == 0)) \
            && printf '  printf -v MIRKOP_RETURNED %s"${format}"%s\n' "${style@Q}" "${freset@Q}" \
            || printf '  printf -v MIRKOP_RETURNED %s"${format}"%s "%s"\n' "${style@Q}" "${freset@Q}" "${fld_itm}"
          else
          ((fcount == 0)) \
            && printf '  printf -v MIRKOP_RETURNED "${format}"\n' \
            || printf '  printf -v MIRKOP_RETURNED "${format}" "%s"\n' "${fld_itm}"
          fi
        else
          [[ -n "${style}" ]] && format="${style}${format}${freset}"
          ((fcount == 0)) \
            && printf '  printf -v MIRKOP_RETURNED "%s"\n' "${format}" \
            || printf '  printf -v MIRKOP_RETURNED "%s" "%s"\n' "${format}" "${fld_itm}"
        fi
      fi
      ;;
    $YAML_LIST)
      FUNCTIONS_TO_INCLUDE['--mirkop-join-list-module']=1
      if ((fcount > 1)); then
        local mint=0 a b c
        [[ -v 'cm[separator]' ]] && ((mint = mint | 1)) && a="${cm[separator]@Q}"
        [[ -v 'cm[padend]' ]] && ((mint = mint | 2)) && b="${cm[padend]@Q}"
        [[ -v 'cm[padstart]' ]] && ((mint = mint | 4)) && c="${cm[padstart]@Q}"
        printf '  --mirkop-join-list-module %d %s %s %s || return 1\n' \
          "${mint}" "${a:-''}" "${b:-''}" "${c:-''}"
        fld_itm="MIRKOP_RETURNED"
      else
        printf '  [[ -n "${out_str}" ]] || return 1\n'
      fi

      if ((declare_style)); then
        ((psformat)) && printf '  MIRKOP_RETURNED="\[${style}\]${%s}\[\x1b[0m\]"' "${style}" "${fld_itm}" \
          || printf '  MIRKOP_RETURNED="${style}${%s}\x1b[0m"' "${style}" "${fld_itm}"
      elif [[ -n "${style}" ]]; then
        ((psformat)) && printf '  MIRKOP_RETURNED="\[%b\]${%s}\[\x1b[0m\]"\n' "${style}" "${fld_itm}" \
          || printf '  MIRKOP_RETURNED="%b${%s}\x1b[0m"\n' "${style}" "${fld_itm}"
      fi
      ;;
  esac
  printf '}\n'
}

function mirkop-generate {
  mirkop-load-config "${1:?no config file}"
  local mn fld_itm mmstr f
  [[ -n "${SSH_TTY@A}" ]] && MIRKOP_LOCALITY='remote'
  readonly MIRKOP_LOCALITY

  for mn in "${MIRKOP_PS1_MODS[@]}" "${MIRKOP_PS2_MODS[@]}"; do
    [[ "${mn}" == '!'* ]] && MODULES_TO_MAKE_PS+=("${mn:1}")
  done

  while ((${#MODULES_TO_MAKE_PS[@]})); do
    mirkop-make-module-fn 1
  done

  local -a mods=()
  ((MIRKOP_HAS_PSR)) && mods+=("${MIRKOP_PSR_MODS[@]}")
  ((MIRKOP_HAS_PST)) && mods+=("${MIRKOP_PST_MODS[@]}")
  ((MIRKOP_HAS_PSH)) && mods+=("${MIRKOP_PSH_MODS[@]}")
  for mn in "${mods[@]}"; do
    [[ "${mn}" == '!'* ]] && MODULES_TO_MAKE+=("${mn:1}")
  done

  while ((${#MODULES_TO_MAKE[@]})); do
    mirkop-make-module-fn 0
  done
  local mod_name="left prompt"

  for f in "${!FUNCTIONS_TO_INCLUDE[@]}"; do "print-${f}"; done
  printf 'function --mirkop-ps1-prompt {\n  declare -i content_len=0\n'
  local -i fcount="${#MIRKOP_PS1_MODS[@]}"
  if ((fcount)); then
    local fld_itm='${fields[@]}'
    if ((fcount > 1)); then
      printf '  declare -a fields=()\n\n'
      make-fields-content 'fields' 1 0 "${MIRKOP_PS1_MODS[@]}"
    elif ((fcount != 0)); then
      printf '  declare -- out_str\n'
      make-fields-content 'out_str' 1 0 "${MIRKOP_PS1_MODS[0]}"
      fld_itm='${out_str}'
    fi
  fi
  printf '\n  printf -v PS1 "%s" "%s"\n' "${MIRKOP_PS1}" "${fld_itm}"
  printf '}\n'

  if ((MIRKOP_HAS_PS2)); then
    mod_name="continuation prompt"
    printf 'function --mirkop-ps2-prompt {\n  declare -i content_len=0\n'
    local -i fcount="${#MIRKOP_PS2_MODS[@]}"
    if ((fcount)); then
      local fld_itm='${fields[@]}'
      if ((fcount > 1)); then
        printf '  declare -a fields=()\n\n'
        make-fields-content 'fields' 1 0 "${MIRKOP_PS2_MODS[@]}"
      elif ((fcount != 0)); then
        printf '  declare -- out_str\n'
        make-fields-content 'out_str' 1 0 "${MIRKOP_PS2_MODS[0]}"
        fld_itm='${out_str}'
      fi
    fi
    printf '\n  printf -v PS2 "%s" "%s"\n' "${MIRKOP_PS2}" "${fld_itm}"
    printf '}\n'
  fi

  if ((MIRKOP_HAS_PSR)); then
    mod_name="right prompt"
    printf 'function --mirkop-psr-prompt {\n  declare -i content_len=0\n'
    local -i fcount="${#MIRKOP_PSR_MODS[@]}"
    if ((fcount)); then
      local fld_itm='${fields[@]}'
      if ((fcount > 1)); then
        printf '  declare -a fields=()\n\n'
        make-fields-content 'fields' 0 0 "${MIRKOP_PSR_MODS[@]}"
      elif ((fcount != 0)); then
        printf '  declare -- out_str\n'
        make-fields-content 'out_str' 0 0 "${MIRKOP_PSR_MODS[0]}"
        fld_itm='${out_str}'
      fi
    fi
    MIRKOP_PSR=$'\x1b[%dC'"${MIRKOP_PSR}"$'\x1b[0G'
    ((MIRKOP_PSR_FLEN > 0)) && : "(content_len + ${MIRKOP_PSR_FLEN})" || : 'content_len'
    printf '\n  printf "%s" $((COLUMNS - %s)) "%s"\n' "${MIRKOP_PSR}" "${_}" "${fld_itm}"
    printf '}\n'
  fi

  if ((MIRKOP_HAS_PST)); then
    mod_name="transient left prompt"
    printf 'function --mirkop-pst-prompt {\n  declare -i content_len=0\n'
    local -i fcount="${#MIRKOP_PST_MODS[@]}"
    if ((fcount)); then
      local fld_itm='${fields[@]}'
      if ((fcount > 1)); then
        printf '  declare -a fields=()\n\n'
        make-fields-content 'fields' 0 0 "${MIRKOP_PST_MODS[@]}"
      elif ((fcount != 0)); then
        printf '  declare -- out_str\n'
        make-fields-content 'out_str' 0 0 "${MIRKOP_PST_MODS[0]}"
        fld_itm='${out_str}'
      fi
    fi
    MIRKOP_PST=$'\x1b[A\x1b[0G\x1b[0K'"${MIRKOP_PST}${MIRKOP_PST_FMT}"
    printf '\n  printf "%s" "%s" "${MIRKOP_CMD_LINE}"\n' "${MIRKOP_PST}" "${fld_itm}"
    if ((MIRKOP_HAS_PSH)); then
      printf '  declare -i colm=$((%d + content_len + ${#MIRKOP_CMD_LINE}))\n' "${MIRKOP_PST_FLEN}"
      printf '  --mirkop-psh-prompt\n'
    fi
    printf '}\n'
  fi

  if ((MIRKOP_HAS_PSH)); then
    mod_name="transient right prompt"
    printf 'function --mirkop-psh-prompt {\n  declare -i content_len=0\n'
    local -i fcount="${#MIRKOP_PSH_MODS[@]}"
    if ((fcount)); then
      local fld_itm='${fields[@]}'
      if ((fcount > 1)); then
        printf '  declare -a fields=()\n\n'
        make-fields-content 'fields' 0 0 "${MIRKOP_PSH_MODS[@]}"
      elif ((fcount != 0)); then
        printf '  declare -- out_str\n'
        make-fields-content 'out_str' 0 0 "${MIRKOP_PSH_MODS[0]}"
        fld_itm='${out_str}'
      fi
    fi
    if ((MIRKOP_HAS_PST)); then
      ((MIRKOP_PSH_FLEN > 0)) && : "(content_len + ${MIRKOP_PSH_FLEN})" || : 'content_len'
      printf '  declare -- colp="$((COLUMNS - colm - %s))"\n' "${_}"
    else
      printf '  declare -- colp="$((COLUMNS - content_len))"\n' "${_}"
    fi
    if ((MIRKOP_HAS_PST)); then
      MIRKOP_PSH=$'\x1b[%dC'"${MIRKOP_PSH}"$'\n'
    else
      MIRKOP_PSH=$'\x1b[A\x1b[%dC%s'"${MIRKOP_PSH}"$'\n'
    fi
    printf '\n  printf "%s" "${colp}" "%s"\n' "${MIRKOP_PSH}" "${fld_itm}"
    printf '}\n'
  fi

cat - <<EOF

declare -g MIRKOP_LAST_PWDT=''
declare -g MIRKOP_PS1_TIME=''
declare -g MIRKOP_CMD_TIME=''
declare -g MIRKOP_CMD_TOOK=''
declare -g MIRKOP_CMD_LINE=''
declare -g MIRKOP_CMD_CONT=''
declare -gi MIRKOP_CMD_MEHH=0
declare -gi MIRKOP_TINT_MASK='${MIRKOP_TINT_MASK}'
declare -gi MIRKOP_NOCMD_PST=0
declare -gi MIRKOP_LAST_STATUS=0
EOF

  if ((${#CACHE_NAMES_TTL[@]} > 0)); then
    : ''; for ((u = 0;u < ${#CACHE_NAMES_TTL[@]}; u++)); do : "${_:+${_##*\ }} ${_:-$((EPOCHSECONDS - 43200))}"; done
    printf 'declare -ga MIRKOP_CACHE_TTL=(%s)\n' "${_}"
    printf 'declare %s %s=()\n' ${CACHE_NAMES_TTL[@]}
    unset u
  fi
  ((FUNCTIONS_TO_INCLUDE['--mirkop-git-info'])) && printf 'declare -gA MIRKOP_GIT_INFO=()\n'
  ((FUNCTIONS_TO_INCLUDE['--mirkop-tint'])) && printf 'declare -ga MIRKOP_PWD_TINT=()\n'

  local pst_command_name="--mirkop-pst-prompt"
  if ((MIRKOP_HAS_PSH)); then
    ((!MIRKOP_HAS_PST)) && pst_command_name="--mirkop-psh-prompt"
    MIRKOP_HAS_PST=1
  fi
  local lines=(
    ''
    'function --mirkop-on-return {'
  )
  ((MIRKOP_CMD_IGNORE)) && lines+=(
  '  ((MIRKOP_CMD_MEHH && HISTCMD > 1 && ${#READLINE_LINE} > 0 && ${#MIRKOP_CMD_CONT} > 0)) && history -d -1')
  lines+=(
  '  MIRKOP_CMD_CONT="${READLINE_LINE#"${READLINE_LINE%%[![:space:]]*}"}"')
  ((MIRKOP_CMD_IGNORE)) && lines+=(
    '  MIRKOP_CMD_MEHH=$((${#READLINE_LINE} != ${#MIRKOP_CMD_CONT}))'
  )
  ((MIRKOP_HAS_PST)) && lines+=('  MIRKOP_NOCMD_PST=1')
  lines+=(
    '  MIRKOP_CMD_LINE="${READLINE_LINE}"'
    '  MIRKOP_CMD_TIME='
    '  return 0'
    '}'
    'function --mirkop-on-command {'
  )
  ((MIRKOP_HAS_PST)) && lines+=("  ${pst_command_name}" '  MIRKOP_NOCMD_PST=0')
  lines+=(
    '  printf '\''\x1b]0;%s\x07'\'' "${MIRKOP_CMD_CONT:0:32}"'
    '  MIRKOP_CMD_TIME="${EPOCHREALTIME}"'
    '}'
  )

  lines+=(
    'function prompt-times ('
    '  local ps="${PS1@P}"'
    '  printf "${ps}timeit 1000 prompt-left\n"'
    '  timeit 1000 --mirkop-ps1-prompt'
  )
  ((MIRKOP_HAS_PST)) && lines+=('  printf "${ps}timeit 1000 prompt-transient\n"' "  timeit 1000 ${pst_command_name}")
  ((MIRKOP_HAS_PSR)) && lines+=('  printf "${ps}timeit 1000 prompt-right\n"' '  timeit 1000 --mirkop-psr-prompt')
  ((MIRKOP_HAS_PS2)) && lines+=('  printf "${ps}timeit 1000 prompt-continuation\n"' '  timeit 1000 --mirkop-ps2-prompt')
  if ((MIRKOP_HAS_PST || MIRKOP_HAS_PSR || MIRKOP_HAS_PS2)); then
    lines+=(
      '  function --full-prompt {'
      '    --mirkop-ps1-prompt'
    )
    ((MIRKOP_HAS_PST)) && lines+=("    ${pst_command_name}")
    ((MIRKOP_HAS_PSR)) && lines+=('    --mirkop-psr-prompt')
    ((MIRKOP_HAS_PS2)) && lines+=('    --mirkop-ps2-prompt')
    lines+=('  }' '  printf "${ps}timeit 1000 prompt-full-redraw\n"' '  timeit 1000 --full-prompt')
  fi
  lines+=(
    ')'
    'function --mirkop-update-prompt {'
    '  MIRKOP_LAST_STATUS=${?}'
    '  MIRKOP_PS1_TIME="${EPOCHREALTIME}"'
    ''
  )

  ((MIRKOP_HAS_PST)) && lines+=("  ((MIRKOP_NOCMD_PST)) && ${pst_command_name}")
  ((FUNCTIONS_TO_INCLUDE['--mirkop-tint'])) && lines+=('  --mirkop-tint MIRKOP_PWD_TINT "${PWD}"')
  ((MIRKOP_HAS_PSR)) && lines+=('  --mirkop-psr-prompt')
  ((MIRKOP_HAS_PS2)) && lines+=('  --mirkop-ps2-prompt')

  lines+=(
    '  --mirkop-ps1-prompt'
    "  printf '\x1b]0;%s\x07' \"\${MIRKOP_LAST_PWDT}\""
    '}'
    'function mirkop-init {'
    "  PROMPT_COMMAND=('--mirkop-update-prompt')"
    "  PS0='\${ --mirkop-on-command;}'"
    '  bind -x '\''"\e[998~": "--mirkop-on-return"'\'
    '  bind '\''"\e[999~": accept-line'\'
    '  bind '\''"\C-m": "\e[998~\e[999~"'\'
  )
  ((MIRKOP_CMD_IGNORE)) && lines+=(
    '  local exit_traps="$(trap -p EXIT)"'
    '  trap "${exit_traps:+${exit_traps:9:-6}; }((MIRKOP_CMD_MEHH && HISTCMD > 1)) && history -d -1" EXIT'
  )
  lines+=(
    '  --mirkop-update-prompt'
    '  unset mirkop-init'
    '}'
  )

  printf '%s\n' "${lines[@]}" '#Extra functions {{{'
  print-mls
  print-tint
  print-timeit
  printf '# }}}\n# vim:fileencoding=utf-8:foldmethod=marker\n'
}

function main {
  local conf="${1:?no config file provided}"
  local target="${2:?no target provided}"

  local tmp_file
  read -r tmp_file < <(mktemp)
  if mirkop-generate "${conf}" > "${tmp_file}"; then
    mv "${tmp_file}" "${target}"
  else
    rm -- "${tmp_file}" || true
  fi
  return 0
}

main "${@}"
