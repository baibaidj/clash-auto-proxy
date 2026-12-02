# Clash Auto Proxy (Windows PowerShell + WSL2)

在不开启 Clash Verge **TUN 模式** 的前提下，让 Windows PowerShell 与 WSL2 终端的 CLI 工具（`curl`、`git`、`npm`、`pip` 等）自动跟随 Clash Verge 开关状态：

- **Clash Verge 打开**（本地 `127.0.0.1:7897` 端口处于监听状态）：自动导出 `HTTP_PROXY` / `HTTPS_PROXY` / `NO_PROXY`
- **Clash Verge 关闭**：自动清空代理环境变量，无缝回退到系统/直连网络
- **会话中途实时同步**：通过终端提示符钩子（PowerShell `prompt` / Bash `PROMPT_COMMAND`），无需重开终端即可动态切换

---

## 为什么需要它？

Clash Verge 开启「系统代理」时，只会写入 Windows WinINET 注册表项；而大多数终端 CLI 工具不读取 WinINET，只认 `HTTP_PROXY` / `HTTPS_PROXY` 环境变量。如果直接把代理写死在用户环境变量里，一旦退出 Clash Verge，CLI 就会因为连不上本地 `7897` 端口而报错。

本方案通过毫秒级本地端口监听检测，实现**零维护、免 TUN 模式**的自动切换。

---

## 目录结构

```text
clash-auto-proxy/
├── powershell/
│   └── clash-proxy.ps1      # Windows PowerShell 自动同步脚本
├── wsl/
│   ├── .clash-proxy.sh      # WSL2 Bash 自动同步脚本（带 3s 节流与 80ms 超时）
│   └── .wslconfig.example   # WSL2 镜像网络模式配置（networkingMode=mirrored）
├── install.ps1              # 一键安装脚本
├── LICENSE
└── README.md
```

---

## 快速安装

### 方式一：一键安装（Windows PowerShell + WSL2 Ubuntu）

在项目根目录打开 PowerShell 执行：

```powershell
.\install.ps1
```

可选参数：
- `-SkipWSL`：仅安装 Windows PowerShell 部分
- `-WslDistro <Name>`：指定其他 WSL 发行版名称（默认 `Ubuntu`）

如果是首次启用 WSL2 镜像网络，安装后需要重启一次 WSL：

```powershell
wsl --shutdown
```

### 方式二：手动安装

1. **Windows PowerShell**：
   - 将 `powershell/clash-proxy.ps1` 复制到 `Split-Path $PROFILE` 目录
   - 在 `$PROFILE` 中添加：`. "$PSScriptRoot\clash-proxy.ps1"`
   - 如策略受限，执行：`Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`
2. **WSL2**：
   - 将 `wsl/.wslconfig.example` 复制为 `%USERPROFILE%\.wslconfig`，并执行 `wsl --shutdown`
   - 将 `wsl/.clash-proxy.sh` 复制到 WSL 内的 `~/.clash-proxy.sh`
   - 在 `~/.bashrc` 末尾添加：
     ```bash
     [ -f "$HOME/.clash-proxy.sh" ] && source "$HOME/.clash-proxy.sh"
     ```

---

## 快捷命令

Windows PowerShell 与 WSL 均提供一致的快捷命令：

| 命令 | 作用 |
| :--- | :--- |
| `proxy-status` | 查看 Clash 端口监听状态与当前环境变量 |
| `proxy-off` | 当前终端手动临时关闭代理（暂停该窗口的自动同步） |
| `proxy-on [url]` | 当前终端手动开启代理（默认 `http://127.0.0.1:7897`） |
| `proxy-sync` | 恢复自动同步并立即刷新状态 |

---

## 常见问题

1. **为什么不用 `ping` 测试代理？**
   `ping` 使用 ICMP 协议，永远不会读取 `HTTP_PROXY` / `HTTPS_PROXY` 环境变量。请使用 `curl -I https://www.google.com`（PowerShell 用 `curl.exe -I https://www.google.com`）验证代理连通性。
2. **WSL 中 `sudo apt` 不走代理？**
   `sudo` 默认会重置环境变量，请使用 `sudo -E apt update`。
3. **修改默认端口**
   - PowerShell：修改 `$script:ClashDefaultPort`（如 `7890`）
   - WSL：在 `~/.bashrc` 中 `source ~/.clash-proxy.sh` 之前设置 `export CLASH_PROXY_PORT=7890`
