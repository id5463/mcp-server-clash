# MCP Server — Clash Toggle

通过 Clash Verge (Mihomo) API 开关系统代理、切换节点和模式的 MCP 服务器。

**仅支持 Windows**（使用 `winreg` 控制系统代理）。

## 前置条件

- [Clash Verge](https://github.com/clash-verge-rev/clash-verge-rev) 已安装并运行
- 默认 API 地址: `http://127.0.0.1:9097`
- 默认密钥: `Bearer 1`
- 默认代理地址: `127.0.0.1:7897`

## 安装

```bash
pip install -r requirements.txt
```

## 使用

在 `opencode.jsonc` 中添加：

```jsonc
{
  "mcpServers": {
    "clash-toggle": {
      "type": "stdio",
      "command": "python",
      "args": ["path/to/clash_mcp.py"]
    }
  }
}
```

## 工具

| 工具 | 说明 |
|------|------|
| `proxy_status()` | 查看代理状态和当前节点 |
| `proxy_on()` | 开启系统代理 + 规则模式 |
| `proxy_off()` | 关闭系统代理 + 直连模式 |
| `proxy_list()` | 列出所有代理组和节点 |
| `proxy_switch(group, node)` | 切换节点 |
| `proxy_mode(mode)` | 切换模式 (rule/global/direct) |

## 自定义

如需修改 API 地址或密钥，直接编辑文件顶部常量：
- `BASE` — Clash API 地址
- `HEADERS` — 认证头
- `PROXY` — 系统代理地址
