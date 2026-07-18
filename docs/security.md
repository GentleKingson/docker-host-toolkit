# Security

- 不启用 Docker daemon 的明文 TCP socket。
- 不接收、生成或保存客户端私钥、密码、Registry 凭据或 Token。
- SSH 公钥在写入前使用 `ssh-keygen` 验证，并保存指纹用于审计。
- `daemon.json` 在临时文件中深层合并，并通过 `dockerd --validate` 验证；Docker 重启失败时自动恢复原配置并再次启动服务。
- 破坏性操作要求输入 `YES`；自动化只有显式 `--yes` 才能跳过确认。
- 状态和日志文件不应包含秘密，但其目录仍使用受限权限。

`docker` 组成员可以挂载主机文件系统并取得 root 权限。远程 Docker 用户应视为特权账户，使用独立密钥、来源地址限制和主机级 SSH 策略保护。
