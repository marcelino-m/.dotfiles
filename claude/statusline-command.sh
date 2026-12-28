#!/usr/bin/env bash
# Claude Code status line

input=$(cat)

cwd=$(echo "$input"      | jq -r '.workspace.current_dir // .cwd')
model=$(echo "$input"    | jq -r '.model.display_name // "" | sub(" *\\((?<s>.*) context\\)$"; " (\(.s))")')
effort=$(echo "$input"   | jq -r '.effort.level // empty')
used_pct=$(echo "$input" | jq -r '.context_window.used_percentage // empty')

# Rate-limit windows: usage rate (%) and reset time (epoch seconds)
fh_pct=$(echo "$input"   | jq -r '.rate_limits.five_hour.used_percentage // empty')
fh_reset=$(echo "$input" | jq -r '.rate_limits.five_hour.resets_at // empty')
sd_pct=$(echo "$input"   | jq -r '.rate_limits.seven_day.used_percentage // empty')
sd_reset=$(echo "$input" | jq -r '.rate_limits.seven_day.resets_at // empty')

# Git branch (skip optional locks to avoid conflicts)
git_branch=""
if git -C "$cwd" --no-optional-locks rev-parse --is-inside-work-tree &>/dev/null 2>&1; then
  git_branch=$(git -C "$cwd" --no-optional-locks symbolic-ref --short HEAD 2>/dev/null)
fi

# ---- dim separator ----
SEP="\033[2;37m │ \033[0m"

# Compact "time until" for an epoch-seconds target: 6d2h / 2h30m / 45m
fmt_until() {
  local target=$1 now delta d h m
  now=$(date +%s)
  delta=$(( target - now ))
  if [ "$delta" -le 0 ]; then echo "now"; return; fi
  d=$(( delta / 86400 ))
  h=$(( (delta % 86400) / 3600 ))
  m=$(( (delta % 3600) / 60 ))
  if   [ "$d" -gt 0 ]; then printf "%dd%dh" "$d" "$h"
  elif [ "$h" -gt 0 ]; then printf "%dh%dm" "$h" "$m"
  else                      printf "%dm" "$m"
  fi
}

# Days until an epoch-seconds target, one decimal: 3.4d; hours if <= 1 day
fmt_days_until() {
  local delta=$(( $1 - $(date +%s) ))
  if [ "$delta" -le 86400 ]; then fmt_until "$1"; return; fi
  awk -v s="$delta" 'BEGIN { printf "%.1fd", s / 86400 }'
}

# ANSI color code for a usage percentage: green < 50, yellow < 80, red otherwise
pct_color() {
  if   [ "$1" -ge 80 ]; then echo "0;31"
  elif [ "$1" -ge 50 ]; then echo "0;33"
  else                       echo "0;32"
  fi
}

# ---- sections ----

# Print a section, preceded by the separator unless it's the first one
first=1
section() {
  [ -z "$first" ] && printf "${SEP}"
  first=
  printf "$@"
}

# 1. Git branch  (yellow, with the Octicons branch icon U+F418, a Nerd Font glyph)
if [ -n "$git_branch" ]; then
  section "\033[0;33m%s \xef\x90\x98\033[0m" "$git_branch"
fi

# 2. Model and effort level  (cyan): Opus 5.6 (medium)
if [ -n "$model" ]; then
  section "\033[0;36m%s\033[0m" "$model${effort:+ ($effort)}"
fi

# 3. Context  (magenta, number only)
if [ -n "$used_pct" ]; then
  pct=$(printf "%.0f" "$used_pct")
  section "\033[0;35mctx %d%%\033[0m" "$pct"
fi

# 4. Rate limits as time-to-reset/used-quota, colored by usage
#    5-hour window: 2h15m / 30%   7-day window: 3.4d / 12% (18h30m / 12% on the last day)
if [ -n "$fh_pct" ]; then
  fh_int=$(printf "%.0f" "$fh_pct")
  fh_left=$([ -n "$fh_reset" ] && fmt_until "$fh_reset" || echo "?")
  section "\033[$(pct_color "$fh_int")m%s / %d%%\033[0m" "$fh_left" "$fh_int"
fi
if [ -n "$sd_pct" ]; then
  sd_int=$(printf "%.0f" "$sd_pct")
  sd_left=$([ -n "$sd_reset" ] && fmt_days_until "$sd_reset" || echo "?")
  section "\033[$(pct_color "$sd_int")m%s / %d%%\033[0m" "$sd_left" "$sd_int"
fi
