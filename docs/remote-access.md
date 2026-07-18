# Remote Access

远程访问使用 Docker 原生的 SSH endpoint。主机端创建或复用用户、写入客户端公钥、加入 `docker` 组，并验证和 reload SSH 服务；它不会在主机端创建 Docker Context。

```bash
sudo ./docker-toolkit.sh \
  --action remote-enable \
  --remote-user dockeradmin \
  --client-name workstation \
  --public-key-file ~/.ssh/id_ed25519.pub
```

随后在客户端执行工具显示的 `docker context create` 命令。每个客户端密钥以 `docker-host-toolkit:<name>` 标记。

`remote-disable` 会删除受工具管理的密钥，并撤销由工具添加的 `docker` 组成员关系。工具创建的专用用户默认会被锁定；显式传入 `--delete-remote-users` 时会删除这些用户。工具不会删除复用账户的其他 SSH 密钥，也不会撤销该账户原本已有的 `docker` 组权限。

导出 Context 时可以显式指定可达地址和名称；登记了多个客户端时必须通过 `--client-name` 选择：

```bash
sudo ./docker-toolkit.sh \
  --action context-export \
  --client-name workstation \
  --remote-host docker.example.com \
  --context-name production
```

将用户加入 `docker` 组会授予等同 root 的主机控制能力。只登记可信客户端，并在密钥遗失后立即移除对应条目。
