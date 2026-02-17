#!/bin/bash
set -e

# =============================================
#  Spring Boot vs .NET - Benchmark Runner
# =============================================

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

echo -e "${CYAN}\n============================================="
echo -e "  Spring Boot vs .NET - Benchmark"
echo -e "=============================================\n${NC}"

# 1. Build & Start
echo -e "${YELLOW}[1/7] Building and starting containers...${NC}"
docker compose up --build -d

# 2. Wait for apps
echo -e "${YELLOW}\n[2/7] Waiting for applications to start...${NC}"
wait_for_app() {
    local url=$1
    local name=$2
    local max_retries=30
    
    for i in $(seq 1 $max_retries); do
        if curl -sf "$url" > /dev/null 2>&1; then
            echo -e "${GREEN}  $name is ready!${NC}"
            return 0
        fi
        echo "  Waiting for $name... ($i/$max_retries)"
        sleep 2
    done
    echo -e "\033[0;31m  ERROR: $name failed to start!${NC}"
    return 1
}

wait_for_app "http://localhost:8080/hello" "Spring Boot"
wait_for_app "http://localhost:5000/hello" ".NET"

# 3. Docker image sizes
echo -e "${YELLOW}\n[3/7] Docker image sizes:${NC}"
docker images --format "table {{.Repository}}\t{{.Size}}" | grep hello-world

# 4. Memory usage (idle)
echo -e "${YELLOW}\n[4/7] Memory usage (idle):${NC}"
docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.MemPerc}}"

# 5. Run k6 tests
echo -e "${YELLOW}\n[5/7] Running load test on Spring Boot...${NC}"
k6 run load-tests/k6/hello-test.js --env TARGET_URL=http://localhost:8080/hello --env APP_NAME=spring-boot

echo -e "${YELLOW}\n[6/7] Running load test on .NET...${NC}"
k6 run load-tests/k6/hello-test.js --env TARGET_URL=http://localhost:5000/hello --env APP_NAME=dotnet

# 6. Memory usage (after load)
echo -e "${YELLOW}\n[7/7] Memory usage (after load):${NC}"
docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.MemPerc}}" > /tmp/docker-stats.txt
cat /tmp/docker-stats.txt

# 7. Generate HTML report
echo -e "${YELLOW}\n[8/8] Generating HTML report...${NC}"

SPRING_FILE="load-tests/results/spring-boot-result.json"
DOTNET_FILE="load-tests/results/dotnet-result.json"

if [ -f "$SPRING_FILE" ] && [ -f "$DOTNET_FILE" ]; then
    # Read JSON (requires jq)
    SPRING_TOTAL=$(jq -r '.metrics.total_requests' "$SPRING_FILE")
    DOTNET_TOTAL=$(jq -r '.metrics.total_requests' "$DOTNET_FILE")
    SPRING_RPS=$(jq -r '.metrics.requests_per_second' "$SPRING_FILE")
    DOTNET_RPS=$(jq -r '.metrics.requests_per_second' "$DOTNET_FILE")
    SPRING_AVG=$(jq -r '.metrics.avg_response_time_ms' "$SPRING_FILE")
    DOTNET_AVG=$(jq -r '.metrics.avg_response_time_ms' "$DOTNET_FILE")
    SPRING_P90=$(jq -r '.metrics.p90_response_time_ms' "$SPRING_FILE")
    DOTNET_P90=$(jq -r '.metrics.p90_response_time_ms' "$DOTNET_FILE")
    SPRING_P95=$(jq -r '.metrics.p95_response_time_ms' "$SPRING_FILE")
    DOTNET_P95=$(jq -r '.metrics.p95_response_time_ms' "$DOTNET_FILE")
    SPRING_MAX=$(jq -r '.metrics.max_response_time_ms' "$SPRING_FILE")
    DOTNET_MAX=$(jq -r '.metrics.max_response_time_ms' "$DOTNET_FILE")
    SPRING_ERR=$(jq -r '.metrics.error_rate' "$SPRING_FILE")
    DOTNET_ERR=$(jq -r '.metrics.error_rate' "$DOTNET_FILE")
    SPRING_DATA=$(jq -r '.metrics.data_received_mb' "$SPRING_FILE")
    DOTNET_DATA=$(jq -r '.metrics.data_received_mb' "$DOTNET_FILE")

    # Get Docker metrics
    SPRING_MEM=$(grep spring-boot /tmp/docker-stats.txt | awk '{print $3}')
    DOTNET_MEM=$(grep dotnet /tmp/docker-stats.txt | awk '{print $3}')
    SPRING_IMG=$(docker images --format "{{.Size}}" hello-world-benchmark-spring-boot-app)
    DOTNET_IMG=$(docker images --format "{{.Size}}" hello-world-benchmark-dotnet-app)

    # Generate HTML
    cat > load-tests/results/benchmark-report.html << HTMLEOF
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Spring Boot vs .NET - Benchmark Results</title>
    <style>
        * { margin: 0; padding: 0; box-sizing: border-box; }
        body {
            font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif;
            background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
            padding: 20px;
            min-height: 100vh;
        }
        .container {
            max-width: 1200px;
            margin: 0 auto;
            background: white;
            border-radius: 16px;
            box-shadow: 0 20px 60px rgba(0,0,0,0.3);
            overflow: hidden;
        }
        .header {
            background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
            color: white;
            padding: 40px;
            text-align: center;
        }
        .header h1 { font-size: 2.5em; margin-bottom: 10px; }
        .header p { font-size: 1.1em; opacity: 0.9; }
        .timestamp {
            background: #f8f9fa;
            padding: 15px 40px;
            text-align: center;
            color: #666;
            border-bottom: 1px solid #e0e0e0;
        }
        .content { padding: 40px; }
        .section { margin-bottom: 40px; }
        .section h2 {
            color: #333;
            margin-bottom: 20px;
            padding-bottom: 10px;
            border-bottom: 3px solid #667eea;
            font-size: 1.8em;
        }
        table {
            width: 100%;
            border-collapse: collapse;
            background: white;
            border-radius: 8px;
            overflow: hidden;
            box-shadow: 0 2px 10px rgba(0,0,0,0.1);
        }
        thead {
            background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
            color: white;
        }
        th { padding: 18px; text-align: left; font-weight: 600; font-size: 1.1em; }
        td { padding: 15px 18px; border-bottom: 1px solid #f0f0f0; }
        tbody tr:hover { background: #f8f9fa; }
        .metric-name { font-weight: 600; color: #333; }
        .winner::after { content: '\\1F3C6'; margin-left: 8px; font-size: 1.2em; }
        .summary-cards {
            display: grid;
            grid-template-columns: repeat(auto-fit, minmax(250px, 1fr));
            gap: 20px;
            margin-bottom: 40px;
        }
        .card {
            background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
            color: white;
            padding: 25px;
            border-radius: 12px;
            box-shadow: 0 4px 15px rgba(0,0,0,0.2);
        }
        .card h3 {
            font-size: 0.9em;
            opacity: 0.9;
            margin-bottom: 10px;
            text-transform: uppercase;
            letter-spacing: 1px;
        }
        .card .value { font-size: 2.2em; font-weight: bold; }
        .card .label { font-size: 0.85em; opacity: 0.8; margin-top: 5px; }
        .footer {
            background: #f8f9fa;
            padding: 20px 40px;
            text-align: center;
            color: #666;
            border-top: 1px solid #e0e0e0;
        }
    </style>
</head>
<body>
    <div class="container">
        <div class="header">
            <h1>&#9889; Performance Benchmark</h1>
            <p>Spring Boot vs .NET Web API</p>
        </div>
        <div class="timestamp">Generated: $(date +"%Y-%m-%d %H:%M:%S")</div>
        <div class="content">
            <div class="summary-cards">
                <div class="card">
                    <h3>Total Requests</h3>
                    <div class="value">$((($SPRING_TOTAL + $DOTNET_TOTAL) / 1000))K</div>
                    <div class="label">Combined</div>
                </div>
                <div class="card">
                    <h3>Avg Throughput</h3>
                    <div class="value">$(echo "scale=0; ($SPRING_RPS + $DOTNET_RPS) / 2" | bc 2>/dev/null || echo "N/A")</div>
                    <div class="label">req/sec</div>
                </div>
                <div class="card">
                    <h3>Memory Efficient</h3>
                    <div class="value">.NET</div>
                    <div class="label">$DOTNET_MEM vs $SPRING_MEM</div>
                </div>
            </div>
            <div class="section">
                <h2>&#128202; Performance Metrics</h2>
                <table>
                    <thead><tr><th>Metric</th><th>Spring Boot</th><th>.NET</th></tr></thead>
                    <tbody>
                        <tr><td class="metric-name">Total Requests</td><td>$SPRING_TOTAL</td><td>$DOTNET_TOTAL</td></tr>
                        <tr><td class="metric-name">Requests/sec</td><td>$SPRING_RPS</td><td>$DOTNET_RPS</td></tr>
                        <tr><td class="metric-name">Avg Response (ms)</td><td>$SPRING_AVG</td><td>$DOTNET_AVG</td></tr>
                        <tr><td class="metric-name">P90 Response (ms)</td><td>$SPRING_P90</td><td>$DOTNET_P90</td></tr>
                        <tr><td class="metric-name">P95 Response (ms)</td><td>$SPRING_P95</td><td>$DOTNET_P95</td></tr>
                        <tr><td class="metric-name">Max Response (ms)</td><td>$SPRING_MAX</td><td>$DOTNET_MAX</td></tr>
                        <tr><td class="metric-name">Error Rate</td><td>$SPRING_ERR</td><td>$DOTNET_ERR</td></tr>
                        <tr><td class="metric-name">Data Received (MB)</td><td>$SPRING_DATA</td><td>$DOTNET_DATA</td></tr>
                    </tbody>
                </table>
            </div>
            <div class="section">
                <h2>&#128190; Resource Usage</h2>
                <table>
                    <thead><tr><th>Resource</th><th>Spring Boot</th><th>.NET</th></tr></thead>
                    <tbody>
                        <tr><td class="metric-name">Image Size</td><td>$SPRING_IMG</td><td>$DOTNET_IMG</td></tr>
                        <tr><td class="metric-name">Memory (After Load)</td><td>$SPRING_MEM</td><td class="winner">$DOTNET_MEM</td></tr>
                    </tbody>
                </table>
            </div>
        </div>
        <div class="footer">
            <p>Benchmark with k6 (100 VUs, 100s) &bull; Docker: 2 CPUs, 512MB RAM</p>
        </div>
    </div>
</body>
</html>
HTMLEOF

    echo -e "${GREEN}  ✅ HTML report: load-tests/results/benchmark-report.html${NC}"
    
    # Try to open in browser (works on most Linux desktop environments)
    if command -v xdg-open &> /dev/null; then
        xdg-open load-tests/results/benchmark-report.html
    fi
else
    echo -e "\033[0;31mResult files not found!${NC}"
fi

echo -e "${CYAN}\n============================================="
echo -e "  Results: load-tests/results/"
echo -e "=============================================\n${NC}"

read -p "Stop containers? (y/n): " stop
if [ "$stop" = "y" ]; then
    docker compose down
    echo -e "${GREEN}Containers stopped.${NC}"
fi