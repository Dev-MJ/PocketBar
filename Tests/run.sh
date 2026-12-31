#!/bin/zsh
# Run from an interactive desktop. Test assets never enter the release bundle.
set -eu
cd "${0:A:h}/.."
zsh Tests/unit.sh
zsh Tests/build.sh
out="$PWD/build/tests"
app="$out/PocketBar.app"
if pgrep -x PocketBar >/dev/null; then
  echo "Quit PocketBar before UI testing." >&2
  exit 1
fi
modes=("${1:---ux-test}")
if [[ "$modes[1]" == --all ]]; then
  modes=(--selection-test --login-test --saved-position-test --recovery-test --layout-test --ux-test --menu-test --window --popup-menu --hover-test --refresh-test)
elif [[ "$modes[1]" == --menu-test && "${2:-}" == --window ]]; then
  modes=(--window)
elif [[ "$modes[1]" == --menu-test && "${2:-}" == --popup-menu ]]; then
  modes=(--popup-menu)
fi
for mode in "${modes[@]}"; do
  args=("$mode")
  case "$mode" in
    --selection-test) args=(--check --selection-test); end="Selection and late arrival passed" ;;
    --recovery-test) args=(--check --recovery-test); end="Retry, snapshot cache and slot restoration passed" ;;
    --login-test) args=(--check --login-test -folded YES); end="Login folded=1 hidden=1" ;;
    --saved-position-test) args=(--check --login-test --saved-position-test -folded YES); end="Login folded=1 hidden=1" ;;
    --layout-test) end="Layout and permission checks passed" ;;
    --ux-test) end="UX return" ;;
    --menu-test) end="menu cases complete" ;;
    --window) args=(--menu-test --window); end="menu cases complete" ;;
    --popup-menu) args=(--menu-test --popup-menu); end="menu cases complete" ;;
    --hover-test) end="outside click open=0 panel=0 inline=0 folded=1" ;;
    --refresh-test) end="refresh stopped=1" ;;
    *) echo "Unknown test $mode" >&2; exit 1 ;;
  esac
  log="$out/${mode#--}.log"
  : > "$log"
  open -n --stderr "$log" "$app" --args "${args[@]}"
  for i in {1..180}; do
    if grep -Fq "$end" "$log"; then break; fi
    sleep 0.25
  done
  if pgrep -x PocketBar >/dev/null; then
    osascript -e "tell application \"$app\" to quit"
    sleep 1
  fi
  if pgrep -x PocketBar >/dev/null; then echo 'Test app still running' >&2; exit 1; fi
  tail -6 "$log"
  grep -Fq "$end" "$log" || exit 1
  case "$mode" in
    --menu-test) [[ $(grep -c 'fixture action received' "$log") -eq 2 ]] || exit 1 ;;
    --window) [[ $(grep -c 'fixture window' "$log") -eq 2 ]] || exit 1 ;;
    --popup-menu) [[ $(grep -c 'fixture popup menu verified' "$log") -eq 2 ]] || exit 1 ;;
    --refresh-test)
      grep -q 'added=1' "$log" && grep -q 'unchanged view=1' "$log" && grep -q 'removed=1 preserved=1' "$log" || exit 1 ;;
  esac
  echo "$mode passed"
done
