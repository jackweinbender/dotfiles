# tmux session sharing.
#
# All terminals share one tmux session called "default". Each terminal that
# joins gets its own grouped session ("term-<pid>"): grouped sessions share the
# same windows but track their current window separately, so two terminals can
# look at different windows without mirroring each other.
#
# New terminals ask before joining (Enter = join, n = plain shell). Run `t` to
# join later from a plain shell. VS Code's built-in terminals never join.

# Join (or start) the shared "default" session from this terminal.
t() {
  if [ -n "$TMUX" ]; then
    echo "Already inside tmux." >&2
    return 1
  fi

  # Sweep grouped sessions left over from terminals that died before their
  # EXIT trap could run (SIGKILL, crash, etc.).
  local s
  for s in $(tmux ls -F '#{session_name}' 2>/dev/null | grep '^term-'); do
    kill -0 "${s#term-}" 2>/dev/null || tmux kill-session -t "$s"
  done

  if ! tmux has-session -t default 2>/dev/null; then
    # First terminal: create the persistent base session. It isn't torn down
    # on exit, so its windows survive for the next terminal.
    tmux new-session -s default
    return
  fi

  # Land on a window no other terminal is showing, so nothing mirrors. Only if
  # every window is already on screen, make a new one. Windows are never
  # killed on exit (that could throw away work); a window left behind by a
  # closed terminal is simply reused by the next one, so the count stays at
  # roughly the most terminals you've had open at once.
  local win
  win=$(tmux list-windows -t default -F '#{window_active_clients} #{window_id}' | awk '$1 == 0 { print $2; exit }')
  [ -z "$win" ] && win=$(tmux new-window -d -t default: -P -F '#{window_id}')

  # Remove this terminal's grouped session once we detach, so `tmux ls` doesn't
  # fill up with dead "term-<pid>" entries. (Closing the terminal outright
  # skips this line; the sweep above catches those next time.) Not a trap:
  # zsh runs an EXIT trap set inside a function when the function returns.
  tmux new-session -t default -s "term-$$" \; select-window -t "$win"
  tmux kill-session -t "term-$$" 2>/dev/null
}

# On a new interactive terminal (not already in tmux, not VS Code), offer to join.
if [[ -o interactive && -t 0 && -t 1 && -z "$TMUX" && "$TERM_PROGRAM" != "vscode" ]] && command -v tmux >/dev/null; then
  if tmux has-session -t default 2>/dev/null; then
    read -k 1 -s "reply?Join tmux session? [Y/n] "
  else
    read -k 1 -s "reply?Start tmux session? [Y/n] "
  fi
  echo
  [[ "$reply" == [nN] ]] || t
  unset reply
fi
