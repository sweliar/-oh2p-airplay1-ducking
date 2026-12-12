#!/bin/sh
case "${1:-}" in
  start)
    touch /tmp/airplay2.active
    ubus call led show '{"L":14}' >/dev/null 2>&1 || true
    ;;
  stop)
    rm -f /tmp/airplay2.active
    ubus call led shut '{"L":14}' >/dev/null 2>&1 || true
    ;;
esac
exit 0
