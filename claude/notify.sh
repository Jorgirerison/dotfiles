#!/usr/bin/env bash
# Notificações do Claude Code integradas ao tmux e ao swaync.
#
# Chamado pelos hooks em ~/.claude/settings.json:
#   notify.sh start         (SessionStart)  -> desliga o ✚ na janela do Claude
#   notify.sh stop          (Stop)          -> 🔔 no tmux + "Claude terminou"
#   notify.sh notification  (Notification)  -> 🔔 no tmux + "Claude precisa de você"
#
# O JSON do evento chega pelo stdin.

evento="$1"
input="$(cat)"

campo() { jq -r ".$1 // empty" <<<"$input" 2>/dev/null; }

em_tmux() { [ -n "$TMUX" ] && [ -n "$TMUX_PANE" ]; }

# Está olhando para este pane? (janela ativa, sessão anexada e o kitty
# desse cliente tmux é a janela em foco no Hyprland)
olhando() {
  em_tmux || return 1
  [ "$(tmux display -p -t "$TMUX_PANE" '#{&&:#{window_active},#{session_attached}}')" = 1 ] || return 1

  local foco pid i
  foco="$(hyprctl activewindow -j 2>/dev/null | jq -r '.pid // empty')"
  [ -n "$foco" ] || return 1

  while read -r pid; do
    # sobe alguns níveis de processo até achar o terminal
    for i in 1 2 3 4; do
      pid="$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')"
      [ -z "$pid" ] || [ "$pid" -le 1 ] && break
      [ "$pid" = "$foco" ] && return 0
    done
  done < <(tmux list-clients -t "$TMUX_PANE" -F '#{client_pid}' 2>/dev/null)
  return 1
}

case "$evento" in
  start)
    # no popup (prefix + C-c) a janela por baixo não é do Claude
    [ -n "$CLAUDE_POPUP" ] && exit 0
    em_tmux && tmux set-window-option -t "$TMUX_PANE" monitor-activity off
    exit 0
    ;;
  stop)
    titulo="Claude terminou"
    ;;
  notification)
    # o aviso de "esperando há 60s" duplica o do Stop
    [ "$(campo notification_type)" = idle_prompt ] && exit 0
    titulo="Claude precisa de você"
    ;;
  *)
    exit 0
    ;;
esac

if em_tmux; then
  local_nome="$(tmux display -p -t "$TMUX_PANE" '#S:#I')"
  # bell no próprio pane: acende o 🔔 na barra do tmux
  tty="$(tmux display -p -t "$TMUX_PANE" '#{pane_tty}')"
  [ -w "$tty" ] && printf '\a' >"$tty"
else
  cwd="$(campo cwd)"
  local_nome="$(basename "${cwd:-$PWD}")"
fi

olhando && exit 0

corpo="$local_nome"
msg="$(campo message)"
[ "$evento" = notification ] && [ -n "$msg" ] && corpo="$local_nome — $msg"

notify-send -a "Claude Code" "$titulo" "$corpo"
exit 0
