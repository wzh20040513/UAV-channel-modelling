#!/bin/bash
# ========================================
# 快速部署脚本 - UAV 项目
# 用法：./deploy.sh [start|stop|restart|logs]
# ========================================

set -e

# 颜色输出
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

PROJECT_NAME="uav"
COMPOSE_FILE="docker-compose.yml"

# ========================================
# 函数定义
# ========================================

log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

check_prerequisites() {
    log_info "检查前置条件..."
    
    if ! command -v docker &> /dev/null; then
        log_error "Docker 未安装，请先安装 Docker"
        exit 1
    fi
    
    if ! command -v docker-compose &> /dev/null; then
        log_error "Docker Compose 未安装，请先安装 Docker Compose"
        exit 1
    fi
    
    if [ ! -f ".env" ]; then
        log_warn ".env 文件不存在，从 .env.example 复制..."
        cp .env.example .env
        log_warn "请修改 .env 文件中的配置，特别是 SECRET_KEY"
        exit 1
    fi
    
    log_info "前置条件检查通过"
}

build_frontend() {
    log_info "构建前端..."
    cd frontend
    
    if [ ! -d "node_modules" ]; then
        log_info "安装前端依赖..."
        npm install
    fi
    
    log_info "编译前端代码..."
    npm run build
    
    cd ..
    log_info "前端构建完成"
}

start_containers() {
    log_info "启动 Docker 容器..."
    docker-compose -f $COMPOSE_FILE up -d
    
    log_info "等待服务启动..."
    sleep 5
    
    # 检查后端健康状态
    max_retries=30
    retry_count=0
    while [ $retry_count -lt $max_retries ]; do
        if curl -s http://localhost:8000/docs > /dev/null; then
            log_info "后端服务已启动"
            break
        fi
        retry_count=$((retry_count + 1))
        log_warn "等待后端启动... ($retry_count/$max_retries)"
        sleep 1
    done
    
    if [ $retry_count -eq $max_retries ]; then
        log_error "后端启动超时，请检查日志"
        docker-compose logs backend
        exit 1
    fi
    
    log_info "所有服务已启动"
    log_info "前端访问地址: http://localhost"
    log_info "后端 API 地址: http://localhost:8000"
    log_info "Swagger 文档: http://localhost:8000/docs"
}

stop_containers() {
    log_info "停止 Docker 容器..."
    docker-compose -f $COMPOSE_FILE down
    log_info "容器已停止"
}

restart_containers() {
    log_info "重启 Docker 容器..."
    docker-compose -f $COMPOSE_FILE restart
    log_info "容器已重启"
}

show_logs() {
    log_info "显示服务日志（按 Ctrl+C 退出）..."
    docker-compose -f $COMPOSE_FILE logs -f
}

# ========================================
# 主程序
# ========================================

case "${1:-start}" in
    start)
        check_prerequisites
        build_frontend
        start_containers
        ;;
    stop)
        stop_containers
        ;;
    restart)
        stop_containers
        start_containers
        ;;
    logs)
        show_logs
        ;;
    *)
        log_error "未知命令: $1"
        echo "用法: $0 [start|stop|restart|logs]"
        echo ""
        echo "命令说明:"
        echo "  start   - 构建前端、启动容器（默认）"
        echo "  stop    - 停止所有容器"
        echo "  restart - 重启所有容器"
        echo "  logs    - 显示实时日志"
        exit 1
        ;;
esac
