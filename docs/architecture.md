# Architecture

项目按入口、菜单、功能编排、业务能力和系统适配分层。`docker-toolkit.sh` 只加载 bootstrap；`menus/` 负责输入和路由；`modules/` 编排完整流程；`lib/` 中的函数负责平台、软件包、Docker、SSH 和导出操作。

交互与 `--action` 非交互模式调用相同模块。查看类操作允许普通用户执行，写系统配置的模块在执行前调用 `require_root`。失败通过 Bash `ERR` trap 返回原始退出码，中断返回 130。

运行时状态默认保存在 `/var/lib/docker-host-toolkit`，日志默认写入 `/var/log/docker-host-toolkit/toolkit.log`。测试可用 `TOOLKIT_STATE_DIR` 和 `TOOLKIT_LOG_DIR` 将它们重定向到临时目录。

