# tests/lib.sh
set -u
assert_eq() { # actual expected message
  if [ "$1" != "$2" ]; then
    echo "FAIL: $3 (got '$1', expected '$2')" >&2
    exit 1
  fi
  echo "ok: $3"
}
