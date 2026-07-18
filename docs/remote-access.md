# Remote Access

远程访问使用 Docker 原生的 SSH endpoint。主机端创建或复用用户、写入客户端公钥、加入 `docker` 组，并验证和 reload SSH 服务；它不会在主机端创建 Docker Context。

```bash
sudo ./docker-toolkit.sh \
  --action remote-enable \
  --remote-user dockeradmin \
  --client-name workstation \
  --public-key-file ~/.ssh/id_ed25519.pub
```

随后在客户端执行工具显示的 `docker context create` 命令。每个客户端密钥以 `docker-host-toolkit:<name>` 标记，禁用功能只删除这些受工具管理的条目，不删除远程用户或其他 SSH 密钥。

将用户加入 `docker` 组会授予等同 root 的主机控制能力。只登记可信客户端，并在密钥遗失后立即移除对应条目。

