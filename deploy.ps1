# ========================================
# PowerShell 部署脚本 - UAV 项目
# 用法：.\deploy.ps1 -Command start|stop|restart|logs
# ========================================

param(
    [string]$Command = "start"
)

# 颜色函数
function Write-Info {
    Write-Host "[INFO] $args" -ForegroundColor Green
}

function Write-Warn {
    Write-Host "[WARN] $args" -ForegroundColor Yellow
}

function Write-Error {
    Write-Host "[ERROR] $args" -ForegroundColor Red
}

# ========================================
# 前置检查
# ========================================

function Check-Prerequisites {
    Write-Info "检查前置条件..."
    
    # 检查 Docker
    $docker = Get-Command docker -ErrorAction SilentlyContinue
    if (-not $docker) {
        Write-Error "Docker 未安装或不在 PATH 中"
        exit 1
    }
    
    # 检查 Docker Compose
    $dockerCompose = Get-Command docker-compose -ErrorAction SilentlyContinue
    if (-not $dockerCompose) {
        Write-Warn "Docker Compose 未找到，尝试使用 docker compose..."
    }
    
    # 检查 .env 文件
    if (-not (Test-Path ".env")) {
        Write-Warn ".env 文件不存在，从 .env.example 复制..."
        Copy-Item ".env.example" ".env"
        Write-Warn "请修改 .env 文件中的配置，特别是 SECRET_KEY"
        exit 1
    }
    
    Write-Info "前置条件检查通过"
}

# ========================================
# 前端构建
# ========================================

function Build-Frontend {
    Write-Info "构建前端..."
    
    Push-Location frontend
    
    if (-not (Test-Path "node_modules")) {
        Write-Info "安装前端依赖..."
        npm install
    }
    
    Write-Info "编译前端代码..."
    npm run build
    
    Pop-Location
    Write-Info "前端构建完成"
}

# ========================================
# 启动容器
# ========================================

function Start-Containers {
    Write-Info "启动 Docker 容器..."
    docker-compose up -d
    
    Write-Info "等待服务启动..."
    Start-Sleep -Seconds 5
    
    $maxRetries = 30
    $retryCount = 0
    
    while ($retryCount -lt $maxRetries) {
        try {
            $response = Invoke-WebRequest -Uri "http://localhost:8000/docs" -ErrorAction Stop
            Write-Info "后端服务已启动"
            break
        }
        catch {
            $retryCount++
            Write-Warn "等待后端启动... ($retryCount/$maxRetries)"
            Start-Sleep -Seconds 1
        }
    }
    
    if ($retryCount -eq $maxRetries) {
        Write-Error "后端启动超时，请检查日志"
        docker-compose logs backend
        exit 1
    }
    
    Write-Info "所有服务已启动"
    Write-Info "前端访问地址: http://localhost"
    Write-Info "后端 API 地址: http://localhost:8000"
    Write-Info "Swagger 文档: http://localhost:8000/docs"
}

# ========================================
# 停止容器
# ========================================

function Stop-Containers {
    Write-Info "停止 Docker 容器..."
    docker-compose down
    Write-Info "容器已停止"
}

# ========================================
# 重启容器
# ========================================

function Restart-Containers {
    Write-Info "重启 Docker 容器..."
    docker-compose restart
    Write-Info "容器已重启"
}

# ========================================
# 显示日志
# ========================================

function Show-Logs {
    Write-Info "显示服务日志（按 Ctrl+C 退出）..."
    docker-compose logs -f
}

# ========================================
# 主程序
# ========================================

switch ($Command.ToLower()) {
    "start" {
        Check-Prerequisites
        Build-Frontend
        Start-Containers
    }
    "stop" {
        Stop-Containers
    }
    "restart" {
        Stop-Containers
        Start-Containers
    }
    "logs" {
        Show-Logs
    }
    default {
        Write-Error "未知命令: $Command"
        Write-Host ""
        Write-Host "用法: .\deploy.ps1 -Command [start|stop|restart|logs]"
        Write-Host ""
        Write-Host "命令说明:"
        Write-Host "  start   - 构建前端、启动容器（默认）"
        Write-Host "  stop    - 停止所有容器"
        Write-Host "  restart - 重启所有容器"
        Write-Host "  logs    - 显示实时日志"
        exit 1
    }
}
