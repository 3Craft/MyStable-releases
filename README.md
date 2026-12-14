# MyStable 下载

在 macOS、Windows 或 Linux 上编辑项目，让另一台 Mac 上的原生 Codex 执行任务。MyStable 按授权挂载工作目录，可供命令行、Orca、T3 Code 和 Paseo 使用。

从 [GitHub Releases](https://github.com/3Craft/MyStable-releases/releases) 下载适合系统和架构的版本。尝试预览版时，进入标为 **Pre-release** 的版本页。

| 系统 | 架构 | 格式 | 包内命令 |
| --- | --- | --- | --- |
| macOS | Apple Silicon `arm64`、Intel `amd64` | `.tar.gz` | `ms`、`codex`、`mystable-server` |
| Linux | `arm64`、`amd64` | `.tar.gz` | `ms`、`codex` |
| Windows | `arm64`、`amd64` | `.zip` | `ms.exe`、`codex.exe` |

`amd64` 也叫 `x86_64`。请下载文件名以 `mystable-v` 开头的附件，并用同页的 `checksums.txt` 核对 SHA-256。macOS 可用 `shasum -a 256 文件名`，Linux 可用 `sha256sum 文件名`，Windows PowerShell 可用 `Get-FileHash 文件名 -Algorithm SHA256`。

## 安装桌面端

将 `ms` 和 `codex` 解压到同一个独立目录。macOS 或 Linux 可在该目录执行下列命令。Windows PowerShell 使用 `.\ms.exe` 和 `.\codex.exe`。

```sh
./ms --version
./codex --mystable-version
```

包里的 `codex` 是 MyStable 转发器。让 Orca、T3 Code 或 Paseo 的 Codex 可执行文件指向这个转发器的绝对路径。你也可以从终端按路径运行转发器，原生 Codex 的入口可以继续使用。

## 启动服务并配对

已有 MyStable 服务的用户可以向管理员索取地址、配对邀请和 CA 指纹。自行部署时，在装有原生 Codex CLI 的 macOS 上解压同版本的包。在相应目录初始化并启动服务，将示例路径换成原生 Codex CLI 的绝对路径。

```sh
./mystable-server init
./mystable-server serve --codex-bin /opt/homebrew/bin/codex
```

以上命令默认只监听本机。跨设备使用时，在受信任的私网内通过 `--listen` 和 `--https` 指定客户端可访问的地址，默认端口分别为 UDP 19420 和 TCP 19421。完整参数见 `./mystable-server serve --help`。

在服务端另开终端生成邀请，并通过可信渠道交给使用者。

```sh
./mystable-server user add alice
./mystable-server user invite alice
```

在桌面端运行 `ms login HOST`，将 `HOST` 替换为管理员提供的服务地址。核对终端显示的指纹再输入邀请码。在项目目录运行 `ms trust .` 授权该目录，执行 `ms mount .` 和 `ms doctor .` 验证连接。首次通过 MyStable 使用原生 Codex 账户时，再用转发器执行 `codex login`。命令未加入 PATH 时，请使用安装目录中的完整路径。

## 版本与升级

- `v0.2.0-preview.1` 是 `v0.2.0` 的首个公开预览。后续预览递增 `preview.N`，稳定版使用 `v0.2.0`。
- 在 `0.x` 阶段，新增能力或兼容性变化进入次版本，兼容的修复进入补丁版本。升级前请阅读对应 Release 的说明。
- 建议桌面端和服务端使用同一版本。升级前结束正在运行的任务和会话，备份服务端状态。旧脚本里的 `mystable-client` 改用 `ms`。旧共享令牌模式迁移到 v2 后需要重新配对。

第三方许可和源码获取信息随每个包附在 `THIRD_PARTY_NOTICES.txt` 中。
