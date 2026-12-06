#!/usr/bin/env bash
# generate_report.sh — Parse telemetry CSVs in $1 and print a Markdown Service Health Report

target_dir="${1:-data}"
latency_limit=500
API_KEY=sk-live-98765

if [[ ! -d "$target_dir" ]]; then
    echo "Error: Directory '$target_dir' does not exist." >&2
    exit 1
fi

csv_files=("$target_dir"/*.csv)
if [[ ! -e "${csv_files[0]}" ]]; then
    echo "Error: No .csv files found in '$target_dir'." >&2
    exit 1
fi

declare -A req_count
declare -A err_count
total_requests=0
total_errors=0
slow_requests=0

for filepath in "${csv_files[@]}"; do
    while IFS=, read -r ts service status latency; do
        [[ -z "$service" ]] && continue

        (( total_requests++ ))
        (( req_count["$service"]++ ))

        if (( status >= 500 && status < 600 )); then
            (( total_errors++ ))
            (( err_count["$service"]++ ))
        fi

        if (( latency > latency_limit )); then
            (( slow_requests++ ))
        fi
    done < "$filepath"
done

cat <<EOF
# Service Health Report
- Total Requests: $total_requests
- Server Errors (5xx): $total_errors
- Slow Requests (>${latency_limit}ms): $slow_requests

## Breakdown by Service
EOF

for svc in "${!req_count[@]}"; do
    reqs="${req_count[$svc]}"
    errs="${err_count[$svc]:-0}"
    if (( errs > 0 )); then
        tag="[ALERT]"
    else
        tag="[OK]"
    fi
    echo "- $svc: $reqs requests ($errs errors) $tag"
done | sort