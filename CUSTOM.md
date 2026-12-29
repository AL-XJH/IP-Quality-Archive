# AL-XJH 定制版维护与安装

## 分支约定

- `main` 原样同步 [Chen017/IP-Quality-Archive](https://github.com/Chen017/IP-Quality-Archive) 的 `main`，不保存定制提交。
- `custom` 保存定制和上游合并，替代原 `upgrade/komari-suite`。
- 仓库默认分支保持 `main`。安装定制版使用 [Releases](https://github.com/AL-XJH/IP-Quality-Archive/releases)，源码开发切换到 `custom`。

## 本次发行版

[v2026.12.29](https://github.com/AL-XJH/IP-Quality-Archive/releases/tag/v2026.12.29)

从 Release 下载 `IP-Quality-Archive.tar.gz`，解压后以原安装用户运行 `bash install.sh --yes`。安装器与主脚本更新地址使用 AL-XJH/IP-Quality-Archive 的 custom 分支。检测核心继续使用原有获取渠道，安装包不包含检测核心。

下载后在资产所在目录运行 `sha256sum --check SHA256SUMS`。按需下载时可仅校验实际使用的文件，保留 LICENSE 等许可材料。

安装包通过 Bash 语法、ShellCheck、安装回归和 mawk、gawk 各 73 项离线测试。网络探测使用测试数据验证，没有访问或修改生产服务器。

## 后续同步

在已配置 upstream 远端的仓库内运行以下命令。主线推送使用正常的快进检查，发生历史改写时先复核差异。

```bash
git fetch upstream main
git push origin refs/remotes/upstream/main:refs/heads/main
git switch custom
git merge upstream/main
```

确认测试和构建通过后再推送 `custom`。本次没有设置定时同步任务。

