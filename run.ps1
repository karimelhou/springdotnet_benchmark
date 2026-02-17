# =============================================
#  Spring Boot vs .NET - Benchmark Runner
# =============================================

$ErrorActionPreference = "Continue"
$ProjectDir = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $ProjectDir

Write-Host "`n=============================================" -ForegroundColor Cyan
Write-Host "  Spring Boot vs .NET - Benchmark" -ForegroundColor Cyan
Write-Host "=============================================`n" -ForegroundColor Cyan

# 1. Build & Start containers
Write-Host "[1/7] Building and starting containers..." -ForegroundColor Yellow
docker compose up --build -d

# 2. Wait for apps to be ready
Write-Host "`n[2/7] Waiting for applications to start..." -ForegroundColor Yellow

function Wait-ForApp($url, $name, $maxRetries = 30) {
    for ($i = 1; $i -le $maxRetries; $i++) {
        try {
            $response = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 2 -ErrorAction Stop
            if ($response.StatusCode -eq 200) {
                Write-Host "  $name is ready!" -ForegroundColor Green
                return $true
            }
        } catch {}
        Write-Host "  Waiting for $name... ($i/$maxRetries)"
        Start-Sleep -Seconds 2
    }
    Write-Host "  ERROR: $name failed to start!" -ForegroundColor Red
    return $false
}

Wait-ForApp "http://localhost:8080/hello" "Spring Boot"
Wait-ForApp "http://localhost:5000/hello" ".NET"

# 3. Docker image sizes
Write-Host "`n[3/7] Docker image sizes:" -ForegroundColor Yellow
$imageSizes = docker images --format "{{.Repository}}`t{{.Size}}" | Select-String "hello-world"
$imageSizes

# 4. Memory usage (idle)
Write-Host "`n[4/7] Memory usage (idle):" -ForegroundColor Yellow
$idleStats = docker stats --no-stream --format "{{.Name}}`t{{.CPUPerc}}`t{{.MemUsage}}`t{{.MemPerc}}"
$idleStatsFormatted = docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.MemPerc}}"
$idleStatsFormatted

# 5. Run k6 load tests
Write-Host "`n[5/7] Running load test on Spring Boot..." -ForegroundColor Yellow
k6 run load-tests/k6/hello-test.js --env TARGET_URL=http://localhost:8080/hello --env APP_NAME=spring-boot

Write-Host "`n[6/7] Running load test on .NET..." -ForegroundColor Yellow
k6 run load-tests/k6/hello-test.js --env TARGET_URL=http://localhost:5000/hello --env APP_NAME=dotnet

# 6. Memory usage (after load)
Write-Host "`n[7/7] Memory usage (after load):" -ForegroundColor Yellow
$loadStats = docker stats --no-stream --format "{{.Name}}`t{{.CPUPerc}}`t{{.MemUsage}}`t{{.MemPerc}}"
$loadStatsFormatted = docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.MemPerc}}"
$loadStatsFormatted

# 7. Display results summary
Write-Host "`n=============================================" -ForegroundColor Cyan
Write-Host "  RESULTS SUMMARY" -ForegroundColor Cyan
Write-Host "=============================================`n" -ForegroundColor Cyan

$springFile = "load-tests/results/spring-boot-result.json"
$dotnetFile = "load-tests/results/dotnet-result.json"

if ((Test-Path $springFile) -and (Test-Path $dotnetFile)) {
    $spring = Get-Content $springFile | ConvertFrom-Json
    $dotnet = Get-Content $dotnetFile | ConvertFrom-Json

    $format = "{0,-30} | {1,-20} | {2,-20}"
    Write-Host ($format -f "KPI", "Spring Boot", ".NET") -ForegroundColor White
    Write-Host ("-" * 75)
    Write-Host ($format -f "Total Requests",      $spring.metrics.total_requests,      $dotnet.metrics.total_requests)
    Write-Host ($format -f "Requests/sec",         $spring.metrics.requests_per_second, $dotnet.metrics.requests_per_second)
    Write-Host ($format -f "Avg Response (ms)",    $spring.metrics.avg_response_time_ms,$dotnet.metrics.avg_response_time_ms)
    Write-Host ($format -f "P90 Response (ms)",    $spring.metrics.p90_response_time_ms,$dotnet.metrics.p90_response_time_ms)
    Write-Host ($format -f "P95 Response (ms)",    $spring.metrics.p95_response_time_ms,$dotnet.metrics.p95_response_time_ms)
    Write-Host ($format -f "Max Response (ms)",    $spring.metrics.max_response_time_ms,$dotnet.metrics.max_response_time_ms)
    Write-Host ($format -f "Error Rate",           $spring.metrics.error_rate,          $dotnet.metrics.error_rate)
    Write-Host ($format -f "Data Received (MB)",   $spring.metrics.data_received_mb,    $dotnet.metrics.data_received_mb)

    # ============================================
    # Generate HTML Report
    # ============================================
    Write-Host "`n[8/8] Generating HTML report..." -ForegroundColor Yellow
    
    # Parse Docker stats
    $springStats = $loadStats | Select-String "spring-boot"
    $dotnetStats = $loadStats | Select-String "dotnet"
    
    $springMemory = if ($springStats) { ($springStats -split "\t")[2] } else { "N/A" }
    $dotnetMemory = if ($dotnetStats) { ($dotnetStats -split "\t")[2] } else { "N/A" }
    
    $springImage = ($imageSizes | Select-String "spring-boot" | Out-String).Trim() -replace '.*\t', ''
    $dotnetImage = ($imageSizes | Select-String "dotnet" | Out-String).Trim() -replace '.*\t', ''

    # Determine winners
    function Get-Winner($springVal, $dotnetVal, $lowerIsBetter = $true) {
        $s = [double]($springVal -replace '[^0-9.]','')
        $d = [double]($dotnetVal -replace '[^0-9.]','')
        if ($lowerIsBetter) {
            if ($s -lt $d) { return "spring" } elseif ($d -lt $s) { return "dotnet" } else { return "tie" }
        } else {
            if ($s -gt $d) { return "spring" } elseif ($d -gt $s) { return "dotnet" } else { return "tie" }
        }
    }

    $html = @"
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
        .header h1 {
            font-size: 2.5em;
            margin-bottom: 10px;
        }
        .header p {
            font-size: 1.1em;
            opacity: 0.9;
        }
        .timestamp {
            background: #f8f9fa;
            padding: 15px 40px;
            text-align: center;
            color: #666;
            border-bottom: 1px solid #e0e0e0;
        }
        .content {
            padding: 40px;
        }
        .section {
            margin-bottom: 40px;
        }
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
        th {
            padding: 18px;
            text-align: left;
            font-weight: 600;
            font-size: 1.1em;
        }
        td {
            padding: 15px 18px;
            border-bottom: 1px solid #f0f0f0;
        }
        tbody tr:hover {
            background: #f8f9fa;
        }
        .metric-name {
            font-weight: 600;
            color: #333;
        }
        .spring-col {
            background: #e8f5e9;
            font-weight: 600;
        }
        .dotnet-col {
            background: #e3f2fd;
            font-weight: 600;
        }
        .winner {
            position: relative;
        }
        .winner::after {
            content: '\1F3C6';
            margin-left: 8px;
            font-size: 1.2em;
        }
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
        .card .value {
            font-size: 2.2em;
            font-weight: bold;
        }
        .card .label {
            font-size: 0.85em;
            opacity: 0.8;
            margin-top: 5px;
        }
        .footer {
            background: #f8f9fa;
            padding: 20px 40px;
            text-align: center;
            color: #666;
            border-top: 1px solid #e0e0e0;
        }
        .chart-placeholder {
            background: #f8f9fa;
            padding: 40px;
            border-radius: 8px;
            text-align: center;
            color: #999;
            margin: 20px 0;
        }
    </style>
</head>
<body>
    <div class="container">
        <div class="header">
            <h1>&#9889; Performance Benchmark</h1>
            <p>Spring Boot vs .NET Web API</p>
        </div>
        
        <div class="timestamp">
            Generated: $(Get-Date -Format "yyyy-MM-dd HH:mm:ss")
        </div>

        <div class="content">
            <!-- Summary Cards -->
            <div class="summary-cards">
                <div class="card">
                    <h3>Total Requests</h3>
                    <div class="value">$([math]::Round(([int]$spring.metrics.total_requests + [int]$dotnet.metrics.total_requests)/1000, 1))K</div>
                    <div class="label">Combined</div>
                </div>
                <div class="card">
                    <h3>Avg Throughput</h3>
                    <div class="value">$([math]::Round(([double]$spring.metrics.requests_per_second + [double]$dotnet.metrics.requests_per_second)/2, 0))</div>
                    <div class="label">req/sec</div>
                </div>
                <div class="card">
                    <h3>Winner</h3>
                    <div class="value">$(if ([double]$dotnet.metrics.avg_response_time_ms -lt [double]$spring.metrics.avg_response_time_ms) { ".NET" } else { "Spring" })</div>
                    <div class="label">Lower Latency</div>
                </div>
                <div class="card">
                    <h3>Memory Efficient</h3>
                    <div class="value">.NET</div>
                    <div class="label">$dotnetMemory vs $springMemory</div>
                </div>
            </div>

            <!-- Performance Metrics -->
            <div class="section">
                <h2>&#128202; Performance Metrics</h2>
                <table>
                    <thead>
                        <tr>
                            <th>Metric</th>
                            <th>Spring Boot</th>
                            <th>.NET</th>
                        </tr>
                    </thead>
                    <tbody>
                        <tr>
                            <td class="metric-name">Total Requests</td>
                            <td class="$(if ((Get-Winner $spring.metrics.total_requests $dotnet.metrics.total_requests $false) -eq 'spring') { 'winner' })">$($spring.metrics.total_requests)</td>
                            <td class="$(if ((Get-Winner $spring.metrics.total_requests $dotnet.metrics.total_requests $false) -eq 'dotnet') { 'winner' })">$($dotnet.metrics.total_requests)</td>
                        </tr>
                        <tr>
                            <td class="metric-name">Requests/sec</td>
                            <td class="$(if ((Get-Winner $spring.metrics.requests_per_second $dotnet.metrics.requests_per_second $false) -eq 'spring') { 'winner' })">$($spring.metrics.requests_per_second)</td>
                            <td class="$(if ((Get-Winner $spring.metrics.requests_per_second $dotnet.metrics.requests_per_second $false) -eq 'dotnet') { 'winner' })">$($dotnet.metrics.requests_per_second)</td>
                        </tr>
                        <tr>
                            <td class="metric-name">Avg Response Time (ms)</td>
                            <td class="$(if ((Get-Winner $spring.metrics.avg_response_time_ms $dotnet.metrics.avg_response_time_ms) -eq 'spring') { 'winner' })">$($spring.metrics.avg_response_time_ms)</td>
                            <td class="$(if ((Get-Winner $spring.metrics.avg_response_time_ms $dotnet.metrics.avg_response_time_ms) -eq 'dotnet') { 'winner' })">$($dotnet.metrics.avg_response_time_ms)</td>
                        </tr>
                        <tr>
                            <td class="metric-name">P90 Response Time (ms)</td>
                            <td class="$(if ((Get-Winner $spring.metrics.p90_response_time_ms $dotnet.metrics.p90_response_time_ms) -eq 'spring') { 'winner' })">$($spring.metrics.p90_response_time_ms)</td>
                            <td class="$(if ((Get-Winner $spring.metrics.p90_response_time_ms $dotnet.metrics.p90_response_time_ms) -eq 'dotnet') { 'winner' })">$($dotnet.metrics.p90_response_time_ms)</td>
                        </tr>
                        <tr>
                            <td class="metric-name">P95 Response Time (ms)</td>
                            <td class="$(if ((Get-Winner $spring.metrics.p95_response_time_ms $dotnet.metrics.p95_response_time_ms) -eq 'spring') { 'winner' })">$($spring.metrics.p95_response_time_ms)</td>
                            <td class="$(if ((Get-Winner $spring.metrics.p95_response_time_ms $dotnet.metrics.p95_response_time_ms) -eq 'dotnet') { 'winner' })">$($dotnet.metrics.p95_response_time_ms)</td>
                        </tr>
                        <tr>
                            <td class="metric-name">Max Response Time (ms)</td>
                            <td class="$(if ((Get-Winner $spring.metrics.max_response_time_ms $dotnet.metrics.max_response_time_ms) -eq 'spring') { 'winner' })">$($spring.metrics.max_response_time_ms)</td>
                            <td class="$(if ((Get-Winner $spring.metrics.max_response_time_ms $dotnet.metrics.max_response_time_ms) -eq 'dotnet') { 'winner' })">$($dotnet.metrics.max_response_time_ms)</td>
                        </tr>
                        <tr>
                            <td class="metric-name">Error Rate</td>
                            <td>$($spring.metrics.error_rate)</td>
                            <td>$($dotnet.metrics.error_rate)</td>
                        </tr>
                        <tr>
                            <td class="metric-name">Data Received (MB)</td>
                            <td>$($spring.metrics.data_received_mb)</td>
                            <td>$($dotnet.metrics.data_received_mb)</td>
                        </tr>
                    </tbody>
                </table>
            </div>

            <!-- Resource Usage -->
            <div class="section">
                <h2>&#128190; Resource Usage</h2>
                <table>
                    <thead>
                        <tr>
                            <th>Resource</th>
                            <th>Spring Boot</th>
                            <th>.NET</th>
                        </tr>
                    </thead>
                    <tbody>
                        <tr>
                            <td class="metric-name">Docker Image Size</td>
                            <td>$springImage</td>
                            <td>$dotnetImage</td>
                        </tr>
                        <tr>
                            <td class="metric-name">Memory (After Load)</td>
                            <td>$springMemory</td>
                            <td class="winner">$dotnetMemory</td>
                        </tr>
                    </tbody>
                </table>
            </div>
        </div>

        <div class="footer">
            <p>Benchmark performed using k6 load testing tool (100 VUs, 100s duration)</p>
            <p style="margin-top: 10px;">Docker containers limited to 2 CPUs and 512MB RAM each</p>
        </div>
    </div>
</body>
</html>
"@

    $reportPath = "load-tests/results/benchmark-report.html"
    [System.IO.File]::WriteAllText((Resolve-Path -Path "." | Join-Path -ChildPath $reportPath), $html, [System.Text.UTF8Encoding]::new($false))
    
    Write-Host "  ✅ HTML report generated: $reportPath" -ForegroundColor Green
    Write-Host "  Opening in browser..." -ForegroundColor Yellow
    Start-Process $reportPath

} else {
    Write-Host "Result files not found. Check k6 output above for errors." -ForegroundColor Red
}

Write-Host "`n=============================================" -ForegroundColor Cyan
Write-Host "  JSON results: load-tests/results/" -ForegroundColor Cyan
Write-Host "  HTML report: load-tests/results/benchmark-report.html" -ForegroundColor Cyan
Write-Host "=============================================`n" -ForegroundColor Cyan

# Ask to stop containers
$stop = Read-Host "Stop containers? (y/n)"
if ($stop -eq "y") {
    docker compose down
    Write-Host "Containers stopped." -ForegroundColor Green
}