# Spring Boot vs .NET - Hello World Benchmark

Compare the performance of **Spring Boot (Java 17)** and **.NET 8 (C#)** using a simple `/hello` endpoint under load.

## KPIs Measured

| KPI | Description |
|-----|-------------|
| **Throughput** | Requests per second |
| **Latency** | Avg, Min, Max, P90, P95, P99 response times |
| **Error Rate** | Percentage of failed requests |
| **Docker Image Size** | Size of each container image |
| **Memory Usage** | RAM at idle and under load |
| **CPU Usage** | CPU percentage under load |

## Prerequisites

- **Docker** & **Docker Compose** (v2)
- **k6** (load testing tool) — [Install k6](https://k6.io/docs/get-started/installation/)
- **curl** (for health checks)
- **jq** (optional, for report generation)
- **Bash** (Git Bash on Windows)

## Quick Start

### 1. Build & Start Both Apps

```bash
cd hello-world-benchmark
docker compose up --build -d
```

### 2. Verify Endpoints

```bash
curl http://localhost:8080/hello   # Spring Boot
curl http://localhost:5000/hello   # .NET
```

Both should return: `Hello, World!`

### 3. Run Load Tests (Automated)

```bash
chmod +x scripts/run-benchmarks.sh scripts/generate-report.sh
./scripts/run-benchmarks.sh
```

This will:
- Build and start both containers
- Wait for them to be healthy
- Collect Docker image sizes & memory usage
- Run k6 load tests on Spring Boot, then .NET
- Save results to `load-tests/results/`

### 4. Run Load Tests (Manual)

```bash
# Test Spring Boot
k6 run load-tests/k6/hello-test.js \
  --env TARGET_URL=http://localhost:8080/hello \
  --env APP_NAME=spring-boot

# Test .NET
k6 run load-tests/k6/hello-test.js \
  --env TARGET_URL=http://localhost:5000/hello \
  --env APP_NAME=dotnet
```

### 5. Generate Comparison Report

```bash
./scripts/generate-report.sh
```

Outputs a side-by-side comparison table in `load-tests/results/comparison-report.txt`.

### 6. Stop Containers

```bash
docker compose down
```

## Project Structure

```
hello-world-benchmark/
├── spring-boot-app/         # Java 17 + Spring Boot 3.2
│   ├── src/main/java/...    # HelloController.java
│   ├── pom.xml              # Maven config
│   └── Dockerfile           # Multi-stage build
├── dotnet-app/              # .NET 8 Web API
│   ├── Controllers/         # HelloController.cs
│   ├── Program.cs           # Minimal hosting
│   ├── dotnet-app.csproj
│   └── Dockerfile           # Multi-stage build
├── load-tests/
│   ├── k6/hello-test.js     # k6 load test script
│   └── results/             # Benchmark output (JSON + report)
├── scripts/
│   ├── run-benchmarks.sh    # Automated benchmark runner
│   └── generate-report.sh   # Report generator
└── docker-compose.yml       # Both apps with resource limits
```

## Sample Output

```
KPI                            | Spring Boot          | .NET
------------------------------ + -------------------- + --------------------
Total Requests                 | 45231                | 52847
Requests/sec                   | 452.31               | 528.47
Avg Response Time (ms)         | 12.45                | 8.73
P95 Response Time (ms)         | 28.90                | 18.42
P99 Response Time (ms)         | 45.12                | 31.56
Error Rate                     | 0.00%                | 0.00%
Docker Image Size              | 187MB                | 89MB
```

*(Values are illustrative — actual results depend on your hardware)*





chmod +x run.sh

# Ubuntu/Debian
sudo apt update
sudo apt install -y docker.io docker-compose curl jq

# Install k6
sudo gpg -k
sudo gpg --no-default-keyring --keyring /usr/share/keyrings/k6-archive-keyring.gpg --keyserver hkp://keyserver.ubuntu.com:80 --recv-keys C5AD17C747E3415A3642D57D77C6C491D6AC1D69
echo "deb [signed-by=/usr/share/keyrings/k6-archive-keyring.gpg] https://dl.k6.io/deb stable main" | sudo tee /etc/apt/sources.list.d/k6.list
sudo apt-get update
sudo apt-get install k6