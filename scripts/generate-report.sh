#!/bin/bash

# ===========================================
# Benchmark Comparison Report Generator
# ===========================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
RESULTS_DIR="$PROJECT_DIR/load-tests/results"
REPORT_FILE="$RESULTS_DIR/comparison-report.txt"

SPRING_RESULT="$RESULTS_DIR/spring-boot-result.json"
DOTNET_RESULT="$RESULTS_DIR/dotnet-result.json"
DOCKER_METRICS="$RESULTS_DIR/docker-metrics.json"

# Colors
CYAN='\033[0;36m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${CYAN}Generating comparison report...${NC}\n"

# Check if results exist
if [ ! -f "$SPRING_RESULT" ] || [ ! -f "$DOTNET_RESULT" ]; then
    echo "ERROR: Result files not found. Run ./scripts/run-benchmarks.sh first."
    echo "Expected:"
    echo "  - $SPRING_RESULT"
    echo "  - $DOTNET_RESULT"
    exit 1
fi

# Extract metrics using jq (or python as fallback)
extract_metric() {
    local file=$1
    local key=$2
    if command -v jq &> /dev/null; then
        jq -r ".metrics.$key" "$file"
    elif command -v python3 &> /dev/null; then
        python3 -c "import json; d=json.load(open('$file')); print(d['metrics']['$key'])"
    else
        echo "N/A"
    fi
}

# Build report
cat > "$REPORT_FILE" << 'HEADER'
=====================================================================
   SPRING BOOT vs .NET - HELLO WORLD BENCHMARK COMPARISON REPORT
=====================================================================
HEADER

echo "" >> "$REPORT_FILE"
echo "Date: $(date)" >> "$REPORT_FILE"
echo "" >> "$REPORT_FILE"

# KPI Table
printf '%-30s | %-20s | %-20s\n' "KPI" "Spring Boot" ".NET" >> "$REPORT_FILE"
printf '%-30s-+-%-20s-+-%-20s\n' "------------------------------" "--------------------" "--------------------" >> "$REPORT_FILE"

KPIS=("total_requests" "requests_per_second" "avg_response_time_ms" "min_response_time_ms" "max_response_time_ms" "p90_response_time_ms" "p95_response_time_ms" "p99_response_time_ms" "error_rate" "data_received_mb" "data_sent_mb")
LABELS=("Total Requests" "Requests/sec" "Avg Response Time (ms)" "Min Response Time (ms)" "Max Response Time (ms)" "P90 Response Time (ms)" "P95 Response Time (ms)" "P99 Response Time (ms)" "Error Rate" "Data Received (MB)" "Data Sent (MB)")

for i in "${!KPIS[@]}"; do
    spring_val=$(extract_metric "$SPRING_RESULT" "${KPIS[$i]}")
    dotnet_val=$(extract_metric "$DOTNET_RESULT" "${KPIS[$i]}")
    printf '%-30s | %-20s | %-20s\n' "${LABELS[$i]}" "$spring_val" "$dotnet_val" >> "$REPORT_FILE"
done

# Docker metrics
if [ -f "$DOCKER_METRICS" ]; then
    echo "" >> "$REPORT_FILE"
    echo "---------------------------------------------------------------------" >> "$REPORT_FILE"
    echo "DOCKER METRICS" >> "$REPORT_FILE"
    echo "---------------------------------------------------------------------" >> "$REPORT_FILE"
    spring_size=$(extract_metric_docker "spring_boot" "image_size" 2>/dev/null || echo "N/A")
    dotnet_size=$(extract_metric_docker "dotnet" "image_size" 2>/dev/null || echo "N/A")
    if command -v jq &> /dev/null; then
        spring_size=$(jq -r '.spring_boot.image_size' "$DOCKER_METRICS")
        dotnet_size=$(jq -r '.dotnet.image_size' "$DOCKER_METRICS")
    fi
    printf '%-30s | %-20s | %-20s\n' "Docker Image Size" "$spring_size" "$dotnet_size" >> "$REPORT_FILE"
fi

echo "" >> "$REPORT_FILE"
echo "=====================================================================" >> "$REPORT_FILE"
echo "  NOTE: Both apps were given equal resources (2 CPUs, 512MB RAM)." >> "$REPORT_FILE"
echo "  Lower response times and higher throughput = better performance." >> "$REPORT_FILE"
echo "=====================================================================" >> "$REPORT_FILE"

# Display report
cat "$REPORT_FILE"

echo -e "\n${GREEN}Report saved to: $REPORT_FILE${NC}"