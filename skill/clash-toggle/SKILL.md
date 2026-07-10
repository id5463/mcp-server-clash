---
name: clash-toggle
description: "Full Clash Verge controller: proxy on/off, node switching, latency testing, mode switching via Mihomo API. No admin required for on/off. Use when user mentions VPN, Clash, proxy, 翻墙, 代理, 科学上网, 开启/关闭VPN, 开关Clash, 切换节点, 测速, 切换模式 etc."
version: 2.0.0
author: id5463
license: MIT
platforms: [windows]
metadata:
  tags: [vpn, clash, proxy, network, mihomo-api]
---

# Clash VPN Controller v2

Full Clash Verge controller: proxy toggle, node switching, latency testing, mode switching.

## When to Use

- User asks to turn on/off VPN, Clash, proxy, 翻墙, 代理, 科学上网
- User wants to switch proxy region/node (切换香港/日本/美国)
- User wants to test proxy speed/latency (测速)
- User wants to switch proxy mode (规则/全局/直连)
- User asks about proxy status or current node

## How It Works

- **ON/OFF**: Controls Windows system proxy (registry-level, no admin needed)
- **List/Switch/Test/Mode**: Uses Mihomo REST API at `127.0.0.1:9097` with token authentication
- The API must be enabled in Clash Verge → Settings → External Controller

## All Commands

```powershell
# ======== Basic (no API needed) ========

# Check status (proxy + core + current node via API)
& "C:\Users\a\.agents\skills\clash-toggle\toggle-clash.ps1" status

# Turn VPN ON
& "C:\Users\a\.agents\skills\clash-toggle\toggle-clash.ps1" on

# Turn VPN OFF
& "C:\Users\a\.agents\skills\clash-toggle\toggle-clash.ps1" off

# Safety net (auto-restore after N seconds)
& "C:\Users\a\.agents\skills\clash-toggle\toggle-clash.ps1" on -SafeSecs 30

# ======== API commands (need external controller enabled) ========

# List all proxy groups and their nodes
& "C:\Users\a\.agents\skills\clash-toggle\toggle-clash.ps1" list

# Show group names only
& "C:\Users\a\.agents\skills\clash-toggle\toggle-clash.ps1" groups

# Switch a group to a specific node
& "C:\Users\a\.agents\skills\clash-toggle\toggle-clash.ps1" switch -Group "GLOBAL" -Node "🇯🇵日本 01 | 高级专线"

# Test ALL nodes (ranked by latency)
& "C:\Users\a\.agents\skills\clash-toggle\toggle-clash.ps1" test

# Test a single node
& "C:\Users\a\.agents\skills\clash-toggle\toggle-clash.ps1" test -Node "🇭🇰香港 01 | 高级专线"

# Test with custom URL and timeout
& "C:\Users\a\.agents\skills\clash-toggle\toggle-clash.ps1" test -Url "https://www.google.com" -Timeout 3000

# Switch proxy mode (rule = 规则, global = 全局, direct = 直连)
& "C:\Users\a\.agents\skills\clash-toggle\toggle-clash.ps1" mode -Mode rule
& "C:\Users\a\.agents\skills\clash-toggle\toggle-clash.ps1" mode -Mode global
& "C:\Users\a\.agents\skills\clash-toggle\toggle-clash.ps1" mode -Mode direct
```

## Safety Net

When testing or when network reliability is uncertain, use `-SafeSecs N`. This:
1. Backs up current proxy settings
2. Spawns a background watcher that restores settings after N seconds
3. After making changes, tests internet connectivity
4. If internet works: cancel watcher, keep changes
5. If internet fails: wait for watcher to auto-restore settings

**Always use `-SafeSecs 30` when testing toggle operations.**

## Configuration

| Setting | Value |
|---------|-------|
| Install dir | `C:\Program Files\Clash Verge\` |
| Core binary | `C:\Program Files\Clash Verge\verge-mihomo.exe` |
| GUI app | `C:\Program Files\Clash Verge\clash-verge.exe` |
| Proxy port | `127.0.0.1:7897` |
| API port | `127.0.0.1:9097` |
| API secret | `1` |
| Config dir | `%APPDATA%\io.github.clash-verge-rev.clash-verge-rev\` |
| Service | `clash_verge_service` (runs automatically) |
