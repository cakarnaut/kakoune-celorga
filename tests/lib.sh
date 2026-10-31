# Shared helpers of the script tests.  Usage: . "$(dirname "$0")/lib.sh"
# The tests run with a fixed "today" (CELORGA_TODAY), the C locale and the
# English catalog; the output is the same on every machine. A test checks
# another language by setting CELORGA_LANG for one call.
cd "$(dirname "$0")/.." || exit 1
PLUGIN=$PWD
FIX=$PLUGIN/tests/fixtures
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
export CELORGA_TODAY=2026-10-01 LC_ALL=C.UTF-8 CELORGA_LANG=en
pass=0
fail=0

# eq NAME EXPECTED ACTUAL
eq() {
    if [ "$2" = "$3" ]; then
        pass=$((pass + 1))
    else
        fail=$((fail + 1))
        printf 'FAILED: %s\n--- expected:\n%s\n--- got:\n%s\n\n' "$1" "$2" "$3"
    fi
}

# golden NAME FILE ACTUAL -- compares with tests/golden/FILE.
# Run with UPDATE=1 to write the expected result again.
golden() {
    g=$PLUGIN/tests/golden/$2
    if [ "${UPDATE:-}" = 1 ]; then
        # Never write an error output as the golden result (awk syntax error etc.)
        if printf '%s' "$3" | grep -q 'awk: \|fatal\|syntax error\|No such file'; then
            fail=$((fail + 1))
            printf 'FAILED: %s -- error in the output, golden result not written:\n%s\n' "$1" "$3"
            return
        fi
        printf '%s\n' "$3" > "$g"
        echo "written: tests/golden/$2"
    fi
    if [ -f "$g" ]; then
        eq "$1" "$(cat "$g")" "$3"
    else
        fail=$((fail + 1))
        echo "FAILED: $1 -- tests/golden/$2 missing (make it with UPDATE=1)"
    fi
}

finish() {
    printf '%-24s %s passed, %s failed\n' "$(basename "$0" .sh):" "$pass" "$fail"
    [ "$fail" -eq 0 ]
}
