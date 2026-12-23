# MyStable 下载与安装

在 macOS、Windows 或 Linux 桌面编辑项目，让一台 Mac 上的原生 Codex 执行任务。MyStable 支持终端、Orca、T3 Code 和 Paseo。

## 一键安装桌面端

在 macOS 或 Linux 终端运行以下命令，安装[最新稳定版](https://github.com/3Craft/MyStable-releases/releases/latest)。

```bash
installer="$(curl -fsSL https://raw.githubusercontent.com/3Craft/MyStable-releases/main/install.sh)" && /bin/bash -c "$installer"
```

[查看安装脚本](install.sh)。脚本自动识别 arm64 或 amd64，按发行版清单校验 SHA-256，无需 sudo。默认安装到 `~/.local/bin`，保留原生 `codex`。PATH 中缺少该目录时，脚本会更新 Bash、Zsh 或 Fish 启动配置。重新打开终端即可使用新命令。

- **已有服务器**　选择“申请设备接入”，输入管理员提供的主机名或 IP，例如 `mini.local`。核对服务器 CA 指纹后，把客户端显示的核对码通过可信渠道交给管理员。无需提前创建邀请码。
- **已有邀请码**　选择“使用已有邀请码配对”，先核对 CA 指纹，再输入邀请码。
- **稍后设置**　选择“稍后设置”，需要时执行 `ms join mini.local`。可用 `ms status` 查看申请状态并领取证书。申请有效期为 15 分钟，获批后可在 24 小时内恢复领证。
- **接入桌面应用**　将应用的 Codex 可执行文件指向安装时显示的 `ms-codex` 绝对路径。在准备共享的项目根目录执行 `ms trust .`，再用 `ms doctor .` 验证。配对不会自动共享目录。

如需预填地址，下载并检查脚本后再运行。以下示例中的主机名请换成自己的服务器。

```bash
curl -fsSL https://raw.githubusercontent.com/3Craft/MyStable-releases/main/install.sh -o install.sh
bash install.sh --server mini.local
```

`--no-setup` 只安装，`--no-path` 保留 Shell 启动配置。自定义端口可用 `--server mini.local:20420 --http mini.local:20421`。无人值守时可加 `--fingerprint HEX --no-wait`，其中 HEX 是从管理员处核实的完整 CA 指纹。设备私钥默认存入系统钥匙串。没有钥匙串的机器可显式选择 `--file-key`，此时 Unix 会将私钥存入本机 0600 文件。

## Windows 和手动安装

从 [GitHub Releases](https://github.com/3Craft/MyStable-releases/releases) 下载文件名以 `mystable-v` 开头的对应附件。预览版标有 **Pre-release**。

| 系统 | 架构 | 格式 | 包内命令 |
| --- | --- | --- | --- |
| macOS | Apple Silicon `arm64`、Intel `amd64` | `.tar.gz` | `ms`、`codex`、`mystable-server` |
| Linux | `arm64`、`amd64` | `.tar.gz` | `ms`、`codex` |
| Windows | `arm64`、`amd64` | `.zip` | `ms.exe`、`codex.exe` |

`amd64` 也叫 `x86_64`。请用同页的 `checksums.txt` 核对 SHA-256。macOS 可用 `shasum -a 256 文件名`，Linux 可用 `sha256sum 文件名`，Windows PowerShell 可用 `Get-FileHash 文件名 -Algorithm SHA256`。macOS 包未经 Developer ID 签名和 Apple 公证。第三方许可和源码获取信息随每个包附在 `THIRD_PARTY_NOTICES.txt` 中。

将客户端和转发器解压到同一个独立目录。Windows PowerShell 在该目录执行以下命令。

```powershell
.\ms.exe --version
.\codex.exe --mystable-version
.\ms.exe join mini.local
```

macOS 和 Linux 使用 `./ms` 和 `./codex`。手动安装时请把桌面应用指向包内 `codex` 的绝对路径。首次使用还需确认服务端的原生 Codex 已登录，可通过转发器执行 `codex login status`。

## 管理员部署与审批

在装有原生 Codex CLI 的 Mac 上解压同版本的 macOS 包。在相应目录初始化并启动服务，将示例路径换成原生 Codex CLI 的绝对路径。安装脚本只安装桌面端。

```sh
./mystable-server init
./mystable-server serve --codex-bin /opt/homebrew/bin/codex
```

默认只监听本机。跨设备使用时，在受信任的私网内通过 `--listen` 和 `--https` 指定客户端可访问的地址，默认端口分别为 UDP 19420 和 TCP 19421。完整参数见 `./mystable-server serve --help`。

在服务端另开终端创建用户并获取管理页链接。已有用户可以跳过创建。浏览器需信任核验过的服务端 `ca.pem`，并使用证书覆盖的主机名。管理链接带有一次性管理员票据，请勿转发。

```sh
./mystable-server user add alice
./mystable-server web
```

1. 通过可信渠道把服务器地址和管理页 **Requests** 区域的 CA 指纹发给申请人。
2. 进入 **Requests → Review**，与申请人核对完整代码。设备名称由申请人填写，请勿仅凭名称批准。
3. 选择已启用的归属账号并点 **Approve**。等待中的设备自动领取证书。选 **Reject** 可拒绝申请。批准前该申请不能用于访问服务。
4. 如需撤销已批准设备的访问权，在 **Devices** 中选 **Revoke**。

管理员也可在服务端运行 `./mystable-server device pending` 和 `./mystable-server device approve REQUEST_ID --user alice`。继续使用邀请方式时，运行 `./mystable-server user invite alice`，通过可信渠道交付邀请码和指纹，再由桌面端执行 `ms login HOST`。

## 升级与回滚

### 自动更新

通过脚本安装的 macOS 和 Linux 客户端，从 v0.4.0 起会在后台更新到服务端推荐的版本。正在进行的会话不会中断，重启桌面应用或新开终端会话后使用新版。从更早的版本升级时，先手动运行一次 `ms update`。

服务端只公布版本号。客户端自行从本仓库下载，验证发布签名和 SHA-256 后才切换，不会降级，也不会重装已用 `ms rollback` 退回的版本。Windows 和手动安装的客户端不会自动更新。

| 操作 | 命令 |
| --- | --- |
| 查看更新状态 | `ms version` |
| 只提示，不安装 | `ms config set auto_update notify` |
| 关闭自动更新 | `ms config set auto_update off` |
| 恢复自动更新 | `ms config set auto_update on` |

### 手动升级

升级前先结束会话，备份服务端状态。建议先更新服务端并重启，再更新桌面端。设备申请与 Web 审批要求两端均支持 v0.3.0。v0.2.x 已配对的设备可沿用原有凭据。更早的共享令牌模式需重新配对。

通过脚本安装的 v0.3.0 及以后版本可执行以下命令，按需选择。

| 操作 | 命令 |
| --- | --- |
| 查看更新 | `ms update --check` |
| 更新到最新稳定版 | `ms update` |
| 安装指定稳定版 | `ms update --version v0.3.0` |
| 切回上一份本地安装 | `ms rollback` |

手动安装的用户请成对替换 `ms` 和 `codex`。升级后重新打开桌面应用，并用 `ms daemon restart` 重启正在运行的守护进程。

## 实验性 Client 模式

默认使用 Remote 模式。在 Apple Silicon Mac 上，Client 模式允许受信任的服务器控制桌面端执行工具，适用于 stdio App Server。必须由管理员开启，并在桌面端安装匹配的执行器、对项目单独授予 `ms trust --exec` 权限。绑定工作区和新建或恢复线程时，生效的全局 `AGENTS.override.md` 或 `AGENTS.md` 正文会同步到服务端。只在信任服务端和执行环境时启用。
