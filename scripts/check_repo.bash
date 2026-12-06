#!/usr/bin/env bash
# check_repo.bash — CI Quality Gate: validates structure, syntax, secrets, data, and tests

failures=0

pass() {
    echo "[PASS] $1"
}

fail() {
    echo "[FAIL] $1" >&2
    (( failures++ ))
}

echo "========================================"
echo "       RUNNING CI QUALITY GATE"
echo "========================================"

check_structure() {
    local required_dirs=("data" "scripts" "tests/sample_data")
    local d
    for d in "${required_dirs[@]}"; do
        if [[ -d "$d" ]]; then
            pass "Directory exists:$d/"
        else
            fail "Missing required directory:$d/"
        fi
    done

    if [[ -f "tests/expected_output.txt" ]]; then
        pass "Test fixture exists: tests/expected_output.txt"
    else
        fail "Missing test fixture: tests/expected_output.txt"
    fi
}

check_scripts() {
    local script first_line
    for script in scripts/*.bash; do
        [[ -f "$script" ]] || continue

        IFS= read -r first_line < "$script"
        if [[ "$first_line" == "#!/usr/bin/env bash" || "$first_line" == "#!/usr/bin/bash" ]]; then
            pass "Valid shebang in$script"
        else
            fail "Missing or invalid shebang in$script (got: '$first_line')"
        fi

        if [[ -x "$script" ]]; then
            pass "Executable permission set on$script"
        else
            fail "Script is not executable (run chmod +x$script)"
        fi

        if bash -n "$script"; then
            pass "Syntax OK:$script"
        else
            fail "Bash syntax error in$script"
        fi
    done
}

check_secrets() {
    local secret_pattern='(API_KEY|PASSWORD|SECRET_TOKEN)='
    local matches
    matches=$(grep -rnE --exclude="check_repo.bash" "$secret_pattern" data/ scripts/ 2>/dev/null || true)

    if [[ -z "$matches" ]]; then
        pass "No hardcoded secrets detected in data/ or scripts/"
    else
        fail "Potential hardcoded secret(s) detected:"
        echo "$matches" >&2
    fi
}

check_data() {
    local csv_files=(data/*.csv)
    if [[ ! -e "${csv_files[0]}" ]]; then
        fail "No .csv files found in data/"
        return
    fi

    local csv line_num ts service status latency extra
    local int_regex='^[0-9]+$'

    for csv in "${csv_files[@]}"; do
        if [[ ! -s "$csv" ]]; then
            fail "Empty CSV file:$csv"
            continue
        fi

        line_num=0
        local csv_ok="yes"
        while IFS=, read -r ts service status latency extra; do
            (( line_num++ ))
            [[ -z "$ts" && -z "$service" ]] && continue

            if [[ -z "$ts" || -z "$service" || -n "$extra" || ! "$status" =~ $int_regex || ! "$latency" =~ $int_regex ]]; then
                fail "Malformed row in$csv (line$line_num): expected TIMESTAMP,SERVICE,INT_STATUS,INT_LATENCY"
                csv_ok="no"
            fi
        done < "$csv"

        if [[ "$csv_ok" == "yes" ]]; then
            pass "CSV schema valid:$csv ($line_num rows)"
        fi
    done
}

check_functional_test() {
    local diff_out
    if diff_out=$(diff -u <(./scripts/generate_report.bash tests/sample_data) tests/expected_output.txt 2>&1); then
        pass "Functional test passed: generate_report.bash matches expected_output.txt"
    else
        fail "Functional test failed: generate_report.bash output differs from expected_output.txt"
        echo "$diff_out" >&2
    fi
}

check_structure
check_scripts
check_secrets
check_data
check_functional_test

echo "========================================"
if (( failures == 0 )); then
    echo "RESULT: ALL CHECKS PASSED!"
    exit 0
else
    echo "RESULT:$failures CHECK(S) FAILED!" >&2
    exit 1
fi