# MacBook Pro Battery Life Test / MacBook Pro 电池续航测试

English | [中文](#中文文档)

---

A battery life test script for macOS (and Linux) that uses a local LLM (Ollama) to generate sustained workload, combined with a Xiaomi smart plug for automated charge/discharge cycling.

## Features

- **LLM workload**: Continuously sends inference requests to a local Ollama model to simulate heavy CPU/GPU load
- **Auto charge/discharge**: Controls a Xiaomi smart plug via the Mi Home API — charges below 10%, stops at 95%
- **CSV logging**: Records battery percentage, AC status, and LLM response status at each iteration
- **Safe cleanup**: Properly terminates all background processes on Ctrl+C
- **Configurable**: All settings (model, thresholds, intervals, plug commands) via `.env` file

## Prerequisites

- macOS or Linux
- [Ollama](https://ollama.ai) installed with at least one model pulled (e.g. `ollama pull gemma2`)
- A Xiaomi smart plug with on/off commands captured from the Mi Home Android app (via packet capture)
- curl

## Setup

1. **Clone the repository**:
   ```bash
   git clone https://github.com/your-repo/macbook-pro-battery-test.git
   cd macbook-pro-battery-test
   ```

2. **Create configuration**:
   ```bash
   cp .env.example .env
   ```

3. **Edit `.env`** — fill in your Xiaomi smart plug commands and preferred Ollama model:
   ```
   SOCKET_ON_CMD='curl -s ...'    # Your captured "turn on" curl command
   SOCKET_OFF_CMD='curl -s ...'   # Your captured "turn off" curl command
   OLLAMA_MODEL="gemma2:latest"   # Any Ollama model you've pulled
   ```

4. **Pull an Ollama model** (if not already done):
   ```bash
   ollama pull gemma2
   ```

## Before Running

1. **Disable Sleep**: System Preferences > Energy Saver > Battery tab > "Turn display off after" → Never (or run `caffeinate` in another terminal)
2. **Disable Screen Saver**: System Preferences > Desktop & Screen Saver → "Start after: Never"
3. **Max brightness**: Turn brightness all the way up for consistency
4. **Quit other apps**: Close everything except Terminal for a fair test

## Usage

```bash
./battery-test.sh
```

Press **Ctrl+C** to stop. The script will:
- Terminate the background socket monitor process
- Print a summary (total LLM requests made)
- Save all results to `results/<timestamp>.csv`

## Configuration

All settings are in `.env` (see `.env.example` for defaults):

| Variable | Default | Description |
|----------|---------|-------------|
| `OLLAMA_HOST` | `http://127.0.0.1:11434` | Ollama API endpoint |
| `OLLAMA_MODEL` | `gemma2:latest` | Model to use for inference |
| `BATTERY_LOW_THRESHOLD` | `10` | Battery % to trigger charging |
| `BATTERY_HIGH_THRESHOLD` | `95` | Battery % to stop charging |
| `SOCKET_CHECK_INTERVAL` | `60` | Seconds between battery checks |
| `LLM_REQUEST_INTERVAL` | `10` | Seconds between LLM requests |
| `SOCKET_ON_CMD` | *(required)* | Curl command to turn on smart plug |
| `SOCKET_OFF_CMD` | *(required)* | Curl command to turn off smart plug |

## Results

Results are saved as CSV files in `results/`:

| Counter | Time | Battery Percentage | AC Status | LLM Status |
|---------|------|--------------------|-----------|------------|
| 1 | 2024-06-15 10:00:00 | 98 | 0 | ok |
| 2 | 2024-06-15 10:00:12 | 97 | 0 | ok |
| 3 | 2024-06-15 10:00:24 | 96 | 0 | fail:000 |
| ... | ... | ... | ... | ... |

- **AC Status**: `0` = battery, `1` = AC power
- **LLM Status**: `ok`, `fail:<http_code>`, or `skip`

## How It Works

```
┌─────────────────────────────────────┐
│           battery-test.sh           │
├──────────────┬──────────────────────┤
│  Background  │      Foreground      │
│  Socket      │      LLM Loop        │
│  Monitor     │                      │
│              │  ┌────────────────┐  │
│  Battery     │  │ Check AC +    │  │
│  < 10%?      │  │ Battery %     │  │
│  → Plug ON   │  │                │  │
│              │  │ Battery OK?    │  │
│  Battery     │  │ → Send LLM    │  │
│  > 95%?      │  │   request     │  │
│  → Plug OFF  │  │ → Log to CSV  │  │
│              │  │                │  │
│  (60s loop)  │  │ (10s loop)    │  │
└──────────────┴──────────────────────┘
```

## Capturing Xiaomi Plug Commands

The smart plug on/off commands are captured from the Mi Home Android app:

1. Install a packet capture tool (e.g. HttpCanary) on Android
2. Open Mi Home app, toggle the plug on/off
3. Extract the full curl command from the captured HTTPS request
4. Paste into `.env` as `SOCKET_ON_CMD` / `SOCKET_OFF_CMD`

> **Note**: These tokens expire. If the plug stops responding, re-capture the commands.

## Other Platforms

The script supports Linux via `/sys/class/power_supply/` but is primarily tested on macOS.

## Author

Originally by [Jeff Geerling](http://www.jeffgeerling.com) (2017), refactored for LLM-based testing with smart plug automation.

---

<a id="中文文档"></a>

# 中文文档

基于本地 LLM (Ollama) 的 MacBook Pro 电池续航测试脚本，配合米家智能插座实现自动充放电循环。

## 功能特性

- **LLM 负载测试**: 持续向本地 Ollama 模型发送推理请求，模拟高负载场景
- **自动充放电**: 通过米家 API 控制智能插座 — 电量低于 10% 自动充电，达到 95% 自动断电
- **CSV 数据记录**: 每次迭代记录电池电量、电源状态和 LLM 响应状态
- **安全退出**: Ctrl+C 正确清理所有后台进程
- **灵活配置**: 所有参数（模型、阈值、间隔、插座命令）通过 `.env` 文件配置

## 前置条件

- macOS 或 Linux
- 已安装 [Ollama](https://ollama.ai) 并拉取至少一个模型（如 `ollama pull gemma2`）
- 米家智能插座，并通过抓包获取开关机命令
- curl

## 安装配置

1. **克隆仓库**:
   ```bash
   git clone https://github.com/your-repo/macbook-pro-battery-test.git
   cd macbook-pro-battery-test
   ```

2. **创建配置文件**:
   ```bash
   cp .env.example .env
   ```

3. **编辑 `.env`** — 填入米家插座抓包命令和 Ollama 模型名称:
   ```
   SOCKET_ON_CMD='curl -s ...'    # 抓取的插座开机 curl 命令
   SOCKET_OFF_CMD='curl -s ...'   # 抓取的插座关机 curl 命令
   OLLAMA_MODEL="gemma2:latest"   # 已拉取的 Ollama 模型
   ```

4. **拉取 Ollama 模型**（如尚未拉取）:
   ```bash
   ollama pull gemma2
   ```

## 运行前准备

1. **关闭睡眠**: 系统偏好设置 > 节能 > 电池标签 > "在此时间后关闭显示器" → 永不（或在另一个终端运行 `caffeinate`）
2. **关闭屏幕保护**: 系统偏好设置 > 桌面与屏幕保护程序 → "开始前" → 从不
3. **调高亮度**: 将屏幕亮度调到最高以保证测试一致性
4. **关闭其他应用**: 关闭除终端外的所有应用

## 使用方法

```bash
./battery-test.sh
```

按 **Ctrl+C** 停止测试。脚本会自动：
- 终止后台插座监控进程
- 输出测试统计（总 LLM 请求次数）
- 保存所有结果到 `results/<时间戳>.csv`

## 配置参数

所有配置在 `.env` 文件中（参考 `.env.example`）:

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `OLLAMA_HOST` | `http://127.0.0.1:11434` | Ollama API 地址 |
| `OLLAMA_MODEL` | `gemma2:latest` | 推理使用的模型 |
| `BATTERY_LOW_THRESHOLD` | `10` | 触发充电的电量百分比 |
| `BATTERY_HIGH_THRESHOLD` | `95` | 停止充电的电量百分比 |
| `SOCKET_CHECK_INTERVAL` | `60` | 电池检查间隔（秒）|
| `LLM_REQUEST_INTERVAL` | `10` | LLM 请求间隔（秒）|
| `SOCKET_ON_CMD` | *(必填)* | 插座开机 curl 命令 |
| `SOCKET_OFF_CMD` | *(必填)* | 插座关机 curl 命令 |

## 结果文件

结果以 CSV 格式保存在 `results/` 目录下：

| Counter | Time | Battery Percentage | AC Status | LLM Status |
|---------|------|--------------------|-----------|------------|
| 1 | 2024-06-15 10:00:00 | 98 | 0 | ok |
| 2 | 2024-06-15 10:00:12 | 97 | 0 | ok |
| 3 | 2024-06-15 10:00:24 | 96 | 0 | fail:000 |

- **AC Status**: `0` = 电池供电, `1` = 外接电源
- **LLM Status**: `ok` (成功), `fail:<HTTP状态码>` (失败), `skip` (跳过)

## 工作原理

```
┌─────────────────────────────────────┐
│           battery-test.sh           │
├──────────────┬──────────────────────┤
│   后台进程    │      前台进程        │
│   插座监控    │      LLM 循环        │
│              │                      │
│  电量        │  ┌────────────────┐  │
│  < 10%?      │  │ 检查电源状态   │  │
│  → 插座开机  │  │ 检查电池电量   │  │
│              │  │                │  │
│  电量        │  │ 电量正常?      │  │
│  > 95%?      │  │ → 发送 LLM    │  │
│  → 插座关机  │  │   推理请求     │  │
│              │  │ → 记录到 CSV   │  │
│              │  │                │  │
│  (60秒循环)  │  │ (10秒循环)     │  │
└──────────────┴──────────────────────┘
```

## 抓取米家插座命令

智能插座开关命令通过米家 Android APP 抓包获取：

1. 在 Android 手机上安装抓包工具（如 HttpCanary）
2. 打开米家 APP，手动开关插座
3. 从抓包记录中提取完整的 curl 命令
4. 粘贴到 `.env` 文件的 `SOCKET_ON_CMD` / `SOCKET_OFF_CMD` 中

> **注意**: 这些 Token 会过期。如果插座停止响应，需要重新抓包获取命令。

## 致谢

原脚本由 [Jeff Geerling](http://www.jeffgeerling.com) (2017) 创建，用于 Vagrant 虚拟机负载测试。本项目重构为基于 LLM 的测试方案，并增加了智能插座自动充放电控制。
