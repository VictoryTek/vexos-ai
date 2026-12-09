#!/usr/bin/env bats
# The crash watcher's notification: where "Diagnose with AI" leads.
# `crash-watch` is internal; this is not part of docs/contract.md.

load helpers

APP=io.github.victorytek.VexosAssistant
CALL="--user call -- $APP /io/github/victorytek/VexosAssistant org.freedesktop.Application ActivateAction sava{sv} diagnose-coredump 1 (us) 4242 my-app 0"

setup() {
  common_setup
  install_agents
  vexos pick claude >/dev/null
  export WAYLAND_DISPLAY=wayland-0 STUB_NOTIFY_ACTION=diagnose
  local bin="$BATS_TEST_TMPDIR/bin"
  ln -s "$VEXOS_AI_BIN" "$bin/vexos-ai"
  cat >"$bin/journalctl" <<STUB
#!$BASH
printf '{"_UID":"%s","COREDUMP_COMM":"my-app","COREDUMP_PID":"4242","COREDUMP_EXE":"/bin/my-app","COREDUMP_SIGNAL_NAME":"SIGSEGV"}\n' "$UID"
STUB
  # STUB_PANEL: running, activatable (installed, not running) or absent.
  cat >"$bin/busctl" <<STUB
#!$BASH
printf '%s\n' "\$*" >>"\$STUB_LOG/busctl.log"
case \$2 in
status) [[ \$STUB_PANEL == running ]] ;;
call) [[ \$STUB_PANEL != absent ]] ;;
esac
STUB
  chmod +x "$bin/journalctl" "$bin/busctl"
}

panel_conf() {
  mkdir -p "$HOME/.config/vexos-ai"
  printf '%s\n' "$@" >"$HOME/.config/vexos-ai/notifications.conf"
}

@test "crash-watch: Diagnose opens the panel, not a terminal" {
  STUB_PANEL=activatable run vexos crash-watch
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB_LOG/busctl.log")" = "$CALL" ]
  [ ! -e "$STUB_LOG/terminal.log" ]
}

@test "crash-watch: Diagnose opens a terminal when there is no panel" {
  STUB_PANEL=absent run vexos crash-watch
  [ "$status" -eq 0 ]
  grep -q 'my-app' "$STUB_LOG/terminal.log"
}

@test "crash-watch: an unclicked notification opens nothing" {
  STUB_PANEL=running STUB_NOTIFY_ACTION= run vexos crash-watch
  [ -e "$STUB_LOG/notify.log" ]
  [ ! -e "$STUB_LOG/busctl.log" ]
  [ ! -e "$STUB_LOG/terminal.log" ]
}

@test "crash-watch: quiet while the running panel notifies of crashes" {
  panel_conf 'coredumps = true'
  STUB_PANEL=running run vexos crash-watch
  [ "$status" -eq 0 ]
  [ ! -e "$STUB_LOG/notify.log" ]
}

@test "crash-watch: notifies when the panel is set to but is not running" {
  panel_conf 'coredumps = true'
  STUB_PANEL=activatable run vexos crash-watch
  [ -e "$STUB_LOG/notify.log" ]
}

@test "crash-watch: notifies when the panel's crash notifications are off" {
  panel_conf '# coredumps = true' 'coredumps = false'
  STUB_PANEL=running run vexos crash-watch
  [ -e "$STUB_LOG/notify.log" ]
}

@test "crash-watch: a conf line the panel ignores does not silence it" {
  panel_conf 'coredumps = tr ue'
  STUB_PANEL=running run vexos crash-watch
  [ -e "$STUB_LOG/notify.log" ]
}
