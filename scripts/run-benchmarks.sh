#!/bin/bash
set -e

# ===========================================
# Spring Boot vs .NET Benchmark Runner
# ===========================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
RESULTS_DIR="$PROJECT_DIR/load-tests/results"
K6_SCRIPT="$PROJECT_DIR/load-tests/k6/hello-test.js"

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

echo -e "${CYAN}==========================================="
echo -e "  Spring Boot vs .NET Benchmark"
echo -e "===========================================${NC}"

# Step 1: Build and start containers
echo -e "\n${YELLOW}[1/6] Building Docker images...${NC}"
cd "$PROJECT_DIR"
docker compose build

echo -e "\n${YELLOW}[2/6] Starting containers...${NC}"
docker compose up -d

# Step 2: Wait for apps to be healthy
echo -e "\n${YELLOW}[3/6] Waiting for applications to start...${NC}"

wait_for_app() {
    local url=$1
    local name=$2
    local max_retries=30
    local count=0
    
    while [ $count -lt $max_retries ]; do
        if curl -s -o /dev/null -w "%{http_code}" "$url" | grep -q "200"; then
            echo -e "  ${GREEN}$name is ready!${NC}"
            return 0
        fi
        count=$((count + 1))
        echo "  Waiting for $name... ($count/$max_retries)"
        sleep 2
    done
    echo "  ERROR: $name failed to start!"
    return 1
}

wait_for_app "http://localhost:8080/hello" "Spring Boot"
wait_for_app "http://localhost:5000/hello" ".NET"

# Step 3: Collect startup metrics (image size, container stats)
echo -e "\n${YELLOW}[4/6] Collecting Docker metrics...${NC}"
mkdir -p "$RESULTS_DIR"

# Docker image sizes
echo '{' > "$RESULTS_DIR/docker-metrics.json"
SPRING_IMAGE_SIZE=$(docker images --format '{{.Size}}' hello-world-benchmark-spring-boot-app 2>/dev/null || echo "N/A")
DOTNET_IMAGE_SIZE=$(docker images --format '{{.Size}}' hello-world-benchmark-dotnet-app 2>/dev/null || echo "N/A")
echo "  \"spring_boot\": {" >> "$RESULTS_DIR/docker-metrics.json"
echo "    \"image_size\": \"$SPRING_IMAGE_SIZE\"" >> "$RESULTS_DIR/docker-metrics.json"
echo "  }," >> "$RESULTS_DIR/docker-metrics.json"
echo "  \"dotnet\": {" >> "$RESULTS_DIR/docker-metrics.json"
echo "    \"image_size\": \"$DOTNET_IMAGE_SIZE\"" >> "$RESULTS_DIR/docker-metrics.json"
echo "  }" >> "$RESULTS_DIR/docker-metrics.json"
echo '}' >> "$RESULTS_DIR/docker-metrics.json"

echo -e "  Spring Boot image size: ${GREEN}$SPRING_IMAGE_SIZE${NC}"
echo -e "  .NET image size:        ${GREEN}$DOTNET_IMAGE_SIZE${NC}"

# Memory usage before load
echo -e "\n  Memory usage (idle):"
docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.MemPerc}}" | head -5

# Step 4: Run k6 load tests
echo -e "\n${YELLOW}[5/6] Running load test on Spring Boot...${NC}"
k6 run "$K6_SCRIPT" \
  --env TARGET_URL=http://localhost:8080/hello \
  --env APP_NAME=spring-boot \
  --out json="$RESULTS_DIR/spring-boot-raw.json" \
  2>&1 || true

# Move generated result file
if [ -f "$PROJECT_DIR/results/spring-boot-result.json" ]; then
    mv "$PROJECT_DIR/results/spring-boot-result.json" "$RESULTS_DIR/spring-boot-result.json"
    rmdir "$PROJECT_DIR/results" 2>/dev/null || true
fi

echo -e "\n${YELLOW}Running load test on .NET...${NC}"
k6 run "$K6_SCRIPT" \
  --env TARGET_URL=http://localhost:5000/hello \
  --env APP_NAME=dotnet \
  --out json="$RESULTS_DIR/dotnet-raw.json" \
  2>&1 || true

# Move generated result file
if [ -f "$PROJECT_DIR/results/dotnet-result.json" ]; then
    mv "$PROJECT_DIR/results/dotnet-result.json" "$RESULTS_DIR/dotnet-result.json"
    rmdir "$PROJECT_DIR/results" 2>/dev/null || true
fi

# Step 5: Memory usage after load
echo -e "\n${YELLOW}[6/6] Collecting post-load metrics...${NC}"
echo -e "  Memory usage (after load):"
docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.MemPerc}}" | head -5

# Generate comparison report
echo -e "\n${CYAN}==========================================="
echo -e "  Benchmark Complete!"
echo -e "===========================================${NC}"
echo -e "Results saved in: $RESULTS_DIR/"
echo -e "Run ${GREEN}./scripts/generate-report.sh${NC} for a comparison report.\n"

# Optionally stop containers
read -p "Stop containers? (y/n): " STOP
if [ "$STOP" = "y" ]; then
    docker compose down
    echo "Containers stopped."
fi