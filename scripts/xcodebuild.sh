# Wird von build.sh und test.sh eingebunden.
# xcodebuild (Xcode 27) meldet manchmal Erfolg, beendet sich danach aber minutenlang nicht.
# Deshalb zählt die Schlussmeldung im Protokoll und nicht nur das Prozessende.
# Aufruf: run_xcodebuild <Protokolldatei> <Argumente für xcodebuild>
run_xcodebuild() {
  local log="$1" pid waited=0 status=0
  shift
  : > "$log"
  xcodebuild "$@" > "$log" 2>&1 < /dev/null &
  pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    if grep -qE '^\*\* .*(SUCCEEDED|FAILED) \*\*' "$log"; then
      # Kurz Zeit für ein normales Ende lassen.
      if ((waited >= 10)); then break; fi
      waited=$((waited + 1))
    fi
    sleep 1
  done
  if kill -0 "$pid" 2>/dev/null; then
    disown "$pid"
  else
    wait "$pid" || status=$?
  fi
  if ((status == 0)) && grep -qE '^\*\* .*SUCCEEDED \*\*' "$log" && ! grep -qE '^\*\* .*FAILED \*\*' "$log"; then
    return 0
  fi
  grep -E 'error:|FAILED' "$log" >&2 || tail -20 "$log" >&2
  return 1
}
