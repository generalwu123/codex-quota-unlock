#!/bin/zsh
# 启动打过补丁的 Codex 客户端副本（额度用完仍可发送）。
# 依赖：com.ocx.usage-unlock 常驻代理（https://127.0.0.1:10101）+ ocx 代理（10100）。
exec env CODEX_CLI_PATH=/Users/qmp2/tools/ocx-usage-unlock/codex-shim.sh \
     CODEX_API_BASE_URL=https://127.0.0.1:10101 \
     /Users/qmp2/Applications/ChatGPT.app/Contents/MacOS/ChatGPT
