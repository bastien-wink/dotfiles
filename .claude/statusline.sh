#!/usr/bin/env bash
# Claude Code status line script
# Reads JSON from stdin and outputs:
# project (branch) · Model · 5h X% ⭮ HH:MM · 7j X% ⭮ jour HH:MM · Nk tokens · ADHD · $cost · +N/-N
# Les % sont colorés : vert < 50, jaune 50–80, rouge > 80.

input=$(cat)

dir=$(echo "$input" | jq -r '.workspace.current_dir // "."')
model=$(echo "$input" | jq -r '.model.display_name // "Unknown"' | sed -E 's/ [0-9.]+$//')
cost=$(echo "$input" | jq -r '.cost.total_cost_usd // 0' | awk '{printf "%.2f", $1}')
added=$(echo "$input" | jq -r '.cost.total_lines_added // 0')
removed=$(echo "$input" | jq -r '.cost.total_lines_removed // 0')
usage_pct=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
usage_reset=$(echo "$input" | jq -r '.rate_limits.five_hour.resets_at // empty')
week_pct=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')
week_reset=$(echo "$input" | jq -r '.rate_limits.seven_day.resets_at // empty')
ctx_tokens=$(echo "$input" | jq -r '.context_window.current_usage | if . then (.input_tokens + .cache_creation_input_tokens + .cache_read_input_tokens) else empty end')

# Pourcentage coloré selon le seuil
pct() {
    local n color
    n=$(printf "%.0f" "$1")
    if [ "$n" -gt 80 ]; then color=31; elif [ "$n" -ge 50 ]; then color=33; else color=32; fi
    printf "\033[%sm%s%%\033[0m" "$color" "$n"
}

out=$(basename "$dir")

branch=$(git -C "$dir" branch --show-current 2>/dev/null)
[ -n "$branch" ] && out="$out ($branch)"

out="$out · $model"

if [ -n "$usage_pct" ]; then
    out="$out · 5h $(pct "$usage_pct")"
    [ -n "$usage_reset" ] && out="$out ⭮ $(date -d "@$usage_reset" +%H:%M)"
fi

if [ -n "$week_pct" ]; then
    out="$out · 7j $(pct "$week_pct")"
    [ -n "$week_reset" ] && out="$out ⭮ $(LC_ALL=fr_FR.utf8 date -d "@$week_reset" '+%a %H:%M' | sed 's/\.//')"
fi

if [ -n "$ctx_tokens" ]; then
    out="$out · $((ctx_tokens / 1000))k tokens"
fi

# i-have-adhd : affiché seulement si le plugin est activé ET le drapeau always-on existe
adhd_flag="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/.i-have-adhd-always"
adhd_plugin=$(jq -r '.enabledPlugins["i-have-adhd@i-have-adhd"] // false' "$HOME/.claude/settings.json" 2>/dev/null)
if [ "$adhd_plugin" = "true" ] && [ -f "$adhd_flag" ]; then
    out="$out · ADHD"
fi

out="$out · \$$cost"

if [ "$added" -gt 0 ] || [ "$removed" -gt 0 ]; then
    out="$out · +$added/-$removed"
fi

printf "%s" "$out"
