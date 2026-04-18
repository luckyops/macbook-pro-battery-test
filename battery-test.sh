#!/bin/bash
#
# MacBook Pro Battery Life Test Script
# 通过本地 LLM (Ollama) 持续负载测试电池续航
# 支持米家智能插座自动充放电控制
#
# 原作者: Jeff Geerling, 2017
# 重构: 2024
#
# 用法: cp .env.example .env && 编辑 .env && ./battery-test.sh

set -euo pipefail

# ========== 配置加载 ==========
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ENV_FILE="$SCRIPT_DIR/.env"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "错误: 未找到 .env 配置文件"
  echo "请执行: cp .env.example .env && 编辑 .env 填入实际配置"
  exit 1
fi

# shellcheck source=/dev/null
source "$ENV_FILE"

# 默认值
: "${OLLAMA_HOST:=http://127.0.0.1:11434}"
: "${OLLAMA_MODEL:=gemma2:latest}"
: "${BATTERY_LOW_THRESHOLD:=10}"
: "${BATTERY_HIGH_THRESHOLD:=95}"
: "${SOCKET_CHECK_INTERVAL:=60}"
: "${LLM_REQUEST_INTERVAL:=10}"
: "${SOCKET_ON_CMD:=}"
: "${SOCKET_OFF_CMD:=}"

export OLLAMA_ORIGINS="*"

# ========== 全局状态 ==========
AC=0
BATTERY_PERCENTAGE=100
TIMES_RUN=0
SOCKET_STATE=""          # "on" | "off" | ""
KEEP_RUNNING=1
SOCKET_PID=""
RESULTS_FILE=""

# ========== 工具函数 ==========

check_ac_status() {
  case "$OSTYPE" in
    darwin*) [[ $(pmset -g ps | head -1) =~ "AC Power" ]] && AC=1 || AC=0 ;;
    linux*)  AC=$(cat /sys/class/power_supply/AC/online 2>/dev/null || echo 0) ;;
    *)       AC=0 ;;
  esac
}

check_battery_percentage() {
  case "$OSTYPE" in
    darwin*) BATTERY_PERCENTAGE=$(pmset -g batt | grep -Eo '[0-9]+%' | head -1 | tr -d '%') ;;
    linux*)  BATTERY_PERCENTAGE=$(cat /sys/class/power_supply/BAT0/capacity 2>/dev/null || echo 100) ;;
    *)       BATTERY_PERCENTAGE=100 ;;
  esac
}

log() {
  local timestamp
  timestamp=$(date +"%Y-%m-%d %H:%M:%S")
  echo "[$timestamp] $*"
}

log_to_csv() {
  local llm_status="$1"
  printf "%d,%s,%d,%d,%s\n" \
    "$TIMES_RUN" \
    "$(date +"%Y-%m-%d %H:%M:%S")" \
    "$BATTERY_PERCENTAGE" \
    "$AC" \
    "$llm_status" >> "$RESULTS_FILE"
}

# 插座控制 — 仅在状态变化时执行
control_socket() {
  local target_state="$1"

  if [[ "$SOCKET_STATE" == "$target_state" ]]; then
    return 0
  fi

  case "$target_state" in
    on)
      if [[ -z "$SOCKET_ON_CMD" ]]; then
        log "警告: SOCKET_ON_CMD 未配置，跳过开机"
        return 1
      fi
      eval "$SOCKET_ON_CMD"
      log "插座已开启 (电量 ${BATTERY_PERCENTAGE}%)"
      ;;
    off)
      if [[ -z "$SOCKET_OFF_CMD" ]]; then
        log "警告: SOCKET_OFF_CMD 未配置，跳过关机"
        return 1
      fi
      eval "$SOCKET_OFF_CMD"
      log "插座已关闭 (电量 ${BATTERY_PERCENTAGE}%)"
      ;;
  esac

  SOCKET_STATE="$target_state"
}

# 清理函数 — 退出时调用
cleanup() {
  KEEP_RUNNING=0
  log "正在清理..."

  # 终止后台插座监控进程
  if [[ -n "$SOCKET_PID" ]] && kill -0 "$SOCKET_PID" 2>/dev/null; then
    kill "$SOCKET_PID" 2>/dev/null
    wait "$SOCKET_PID" 2>/dev/null
    log "后台插座监控已停止"
  fi

  # 输出最终统计
  log "测试结束 — 共执行 ${TIMES_RUN} 次 LLM 请求"
  log "结果文件: ${RESULTS_FILE}"
  exit 0
}

# 检查 Ollama 是否就绪
wait_for_ollama() {
  local max_attempts=30
  local attempt=0

  log "等待 Ollama 就绪 (${OLLAMA_HOST})..."

  while [[ $attempt -lt $max_attempts ]]; do
    if curl -sf --max-time 5 "${OLLAMA_HOST}/api/tags" > /dev/null 2>&1; then
      log "Ollama 已就绪"
      return 0
    fi
    attempt=$((attempt + 1))
    sleep 2
  done

  log "错误: Ollama 在 ${max_attempts} 次尝试后仍未就绪"
  log "请确认 ollama 已安装并手动运行: ollama serve"
  exit 1
}

# ========== 初始化 ==========

# 注册信号处理
trap cleanup SIGINT SIGTERM

# 启动 Ollama（如未运行）
if ! pgrep -f "ollama serve" > /dev/null 2>&1; then
  log "启动 ollama serve..."
  ollama serve > /dev/null 2>&1 &
  sleep 2
fi

# 等待 Ollama 就绪
wait_for_ollama

# 检查初始电池状态
check_ac_status
check_battery_percentage

log "初始状态 — 电源: $([ $AC -eq 1 ] && echo "AC" || echo "电池"), 电量: ${BATTERY_PERCENTAGE}%"

# 创建结果文件
RESULTS_DIR="$SCRIPT_DIR/results"
DATE="$(date +"%Y-%m-%d_%H.%M.%S")"
RESULTS_FILE="$RESULTS_DIR/${DATE}.csv"
mkdir -p "$RESULTS_DIR"
touch "$RESULTS_FILE"

# CSV 表头
printf "Counter,Time,Battery Percentage,AC Status,LLM Status\n" >> "$RESULTS_FILE"
log "结果将保存到: ${RESULTS_FILE}"

# ========== 后台: 插座控制循环 ==========
(
  while [[ $KEEP_RUNNING -eq 1 ]]; do
    check_battery_percentage

    if [[ $BATTERY_PERCENTAGE -lt $BATTERY_LOW_THRESHOLD ]]; then
      control_socket "on"
    elif [[ $BATTERY_PERCENTAGE -gt $BATTERY_HIGH_THRESHOLD ]]; then
      control_socket "off"
    fi

    sleep "$SOCKET_CHECK_INTERVAL"
  done
) &
SOCKET_PID=$!

# ========== 前台: LLM 负载循环 ==========
log "开始电池测试 (模型: ${OLLAMA_MODEL})..."
log "按 [Ctrl+C] 停止测试"

while [[ $KEEP_RUNNING -eq 1 ]]; do
  check_ac_status
  check_battery_percentage

  # 仅在电池供电且电量在阈值范围内时执行 LLM 请求
  if [[ $AC -eq 0 ]] \
     && [[ $BATTERY_PERCENTAGE -ge $BATTERY_LOW_THRESHOLD ]] \
     && [[ $BATTERY_PERCENTAGE -le $BATTERY_HIGH_THRESHOLD ]]; then

    TIMES_RUN=$((TIMES_RUN + 1))

    http_code=$(curl -sf -o /dev/null -w "%{http_code}" --max-time 120 \
      -X POST "${OLLAMA_HOST}/v1/chat/completions" \
      -H "Content-Type: application/json" \
      -d "{
        \"model\": \"${OLLAMA_MODEL}\",
        \"messages\": [
          { \"role\": \"user\", \"content\": \"Generate a text about battery performance.\" }
        ],
        \"max_tokens\": 1024
      }" 2>/dev/null) || http_code="000"

    if [[ "$http_code" == "200" ]]; then
      log "#${TIMES_RUN} LLM 请求成功 (电量 ${BATTERY_PERCENTAGE}%)"
      log_to_csv "ok"
    else
      log "#${TIMES_RUN} LLM 请求失败 (HTTP ${http_code}, 电量 ${BATTERY_PERCENTAGE}%)"
      log_to_csv "fail:${http_code}"
    fi

  else
    # 不在执行范围，记录状态
    reason=""
    [[ $AC -eq 1 ]] && reason="AC供电"
    [[ $BATTERY_PERCENTAGE -lt $BATTERY_LOW_THRESHOLD ]] && reason="电量过低(${BATTERY_PERCENTAGE}%)"
    [[ $BATTERY_PERCENTAGE -gt $BATTERY_HIGH_THRESHOLD ]] && reason="电量过高(${BATTERY_PERCENTAGE}%)"
    log "跳过 LLM 请求 — ${reason:-未知原因}"
    log_to_csv "skip"
  fi

  sleep "$LLM_REQUEST_INTERVAL"
done
