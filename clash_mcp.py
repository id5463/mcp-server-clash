"""Clash Toggle MCP Server — 直接调 Clash API + 系统代理"""
import json, urllib.request, winreg
from mcp.server.fastmcp import FastMCP

mcp = FastMCP("clash-toggle")
BASE = "http://127.0.0.1:9097"
HEADERS = {"Authorization": "Bearer 1", "Content-Type": "application/json"}
PROXY = "127.0.0.1:7897"

def _set_system_proxy(enable: bool):
    """开关 Windows 系统代理（不需要管理员权限）"""
    key = winreg.OpenKey(winreg.HKEY_CURRENT_USER,
        r"Software\Microsoft\Windows\CurrentVersion\Internet Settings",
        0, winreg.KEY_SET_VALUE | winreg.KEY_QUERY_VALUE)
    winreg.SetValueEx(key, "ProxyEnable", 0, winreg.REG_DWORD, 1 if enable else 0)
    if enable:
        winreg.SetValueEx(key, "ProxyServer", 0, winreg.REG_SZ, PROXY)
    winreg.CloseKey(key)

def _get(path: str) -> dict:
    req = urllib.request.Request(f"{BASE}{path}", headers=HEADERS)
    with urllib.request.urlopen(req, timeout=5) as r:
        return json.loads(r.read())

def _put(path: str, data: dict):
    body = json.dumps(data).encode()
    req = urllib.request.Request(f"{BASE}{path}", data=body, headers=HEADERS, method="PUT")
    urllib.request.urlopen(req, timeout=5)

@mcp.tool()
def proxy_status() -> str:
    """查看代理状态和当前节点"""
    try:
        version = _get("/version")
        groups = _get("/proxies")
        current = {}
        for name, g in groups.get("proxies", {}).items():
            if g.get("type") == "Selector":
                current[name] = g.get("now", "?")
        return json.dumps({"connected": True, "version": version.get("version",""), "current": current}, ensure_ascii=False)
    except Exception as e:
        return json.dumps({"connected": False, "error": str(e)})

@mcp.tool()
def proxy_on() -> str:
    """开启系统代理 + Clash 规则模式"""
    try:
        _put("/configs", {"mode": "rule"})
        _set_system_proxy(True)
        return json.dumps({"status": "proxy on"})
    except Exception as e:
        return json.dumps({"error": str(e)})

@mcp.tool()
def proxy_off() -> str:
    """关闭系统代理 + Clash 直连模式"""
    try:
        _put("/configs", {"mode": "direct"})
        _set_system_proxy(False)
        return json.dumps({"status": "proxy off"})
    except Exception as e:
        return json.dumps({"error": str(e)})

@mcp.tool()
def proxy_list() -> str:
    """列出所有代理组和节点"""
    try:
        data = _get("/proxies")
        groups = {k: {"type": v.get("type"), "now": v.get("now"), "all": v.get("all", [])[:10]}
                   for k, v in data.get("proxies", {}).items() if v.get("type") in ("Selector", "URLTest", "Fallback")}
        return json.dumps(groups, ensure_ascii=False, indent=2)
    except Exception as e:
        return json.dumps({"error": str(e)})

@mcp.tool()
def proxy_switch(group: str = "GLOBAL", node: str = "") -> str:
    """切换节点"""
    try:
        if node:
            _put(f"/proxies/{group}", {"name": node})
        return json.dumps({"switched": f"{group} -> {node}"})
    except Exception as e:
        return json.dumps({"error": str(e)})

@mcp.tool()
def proxy_mode(mode: str = "rule") -> str:
    """切换模式: rule/global/direct"""
    try:
        _put("/configs", {"mode": mode})
        return json.dumps({"mode": mode})
    except Exception as e:
        return json.dumps({"error": str(e)})

if __name__ == "__main__":
    mcp.run(transport="stdio")
