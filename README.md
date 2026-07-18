# Docker Host Toolkit

面向 Linux 的交互式 Docker 安装、配置、诊断与远程管理脚本工具箱。

Docker Host Toolkit 使用纯 Bash 菜单，不安装全局命令，也不依赖 `dialog`、`fzf` 等终端 UI。它可以安装 Docker Engine、Compose 和 Buildx，检查主机状态，安全合并 `daemon.json`，并通过 SSH 为 Docker Context 准备远程节点。

## 快速开始

```bash
git clone https://github.com/GentleKingson/docker-host-toolkit.git
cd docker-host-toolkit
sudo ./docker-toolkit.sh
```

兼容入口：

```bash
sudo ./install.sh
```

查看状态和快速诊断不需要 root：

```bash
./docker-toolkit.sh --action status
./docker-toolkit.sh --action diagnose
```

## 非交互模式

非交互入口主要面向自动化和测试。修改系统的操作仍会检查 root 权限。

```bash
sudo ./docker-toolkit.sh --action install --yes

# 仅在明确允许删除发行版冲突包时使用
sudo ./docker-toolkit.sh --action install --yes --remove-conflicts

sudo ./docker-toolkit.sh \
  --action remote-enable \
  --remote-user dockeradmin \
  --client-name macbook \
  --public-key-file ./macbook.pub \
  --yes
```

可用操作：`install`、`status`、`diagnose`、`configure`、`update`、`cleanup`、`uninstall`、`remote-enable`、`remote-status`、`remote-disable`、`context-export`。

## 安全原则

- 修改 `/etc/docker/daemon.json` 前执行 Docker 语义验证并创建备份；重启失败时自动恢复。
- 清理、卸载和禁用远程访问要求明确确认。
- 服务端仅保存 SSH 公钥和指纹，不保存私钥、密码或 Token。
- Docker 的 `docker` 组等同于主机 root 权限，只应授予可信用户。
- Docker Context 使用 SSH 传输，不会开放未经 TLS 保护的 TCP daemon 端口。

更多信息见 [架构](docs/architecture.md)、[远程访问](docs/remote-access.md)和[安全说明](docs/security.md)。

## 支持平台

首版正式支持使用 systemd、`amd64` 或 `arm64` 的 Ubuntu、Debian、Fedora、RHEL 和 CentOS 当前维护版本。Rocky Linux 与 AlmaLinux 使用 CentOS 仓库，属于未经 Docker 官方验证的兼容性支持。其他 Linux 系统仍可使用部分状态检查功能。

## 开发

```bash
./scripts/lint.sh
./scripts/test.sh
```

## License

Licensed under the Apache License, Version 2.0. See [LICENSE](LICENSE).
