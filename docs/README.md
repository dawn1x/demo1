# 文档索引

这个仓库记录了两套东西：**QQ 群机器人**和**冒险岛服务端**，都跑在同一台轻量云服务器上。

## 部署文档

| 文档 | 内容 |
|---|---|
| [napcat-setup.md](napcat-setup.md) | NapCat 本地部署（Mac + Docker + Rosetta 加速） |
| [astrbot-config.md](astrbot-config.md) | AstrBot 配置、人格、自研插件、三个 provider 大坑 |
| [maplestory-server.md](maplestory-server.md) | 冒险岛 v83 服务端（HeavenMS）编译部署 |

## 脚本

| 脚本 | 用途 |
|---|---|
| [watchdog.sh](../scripts/watchdog.sh) | NapCat 看门狗：卡死自动重启 + 掉线通知 |
| [tunnel.sh](../scripts/tunnel.sh) | SSH 隧道守护（launchd KeepAlive） |
| [一键配置.bat](../scripts/一键配置.bat) | Windows 端口转发（localhost 客户端用） |
| [一键撤销.bat](../scripts/一键撤销.bat) | 撤销转发 |

## 两个项目的定位

### QQ 机器人：陪伴型 chat agent

```
手机 QQ → NapCat（家里 IP）→ 隧道 → 云端 AstrBot → DeepSeek
```

特点：

- 不追求「完成任务」，追求**对话质量**
- 重人格一致性、记忆、节奏、嘴臭程度
- 工具是锦上添花（搜图、联网搜索），不是核心路径
- 容忍失败：说错话比不说话的代价低

### 冒险岛服务端：确定性服务

```
客户端 → Java 服务端 → MariaDB
```

特点：

- 完全确定的执行路径，没有任何 LLM 参与
- 要求 7x24 稳定、低延迟
- 状态必须一致，不能「大概对」

**这两个的形态差异，正好对应了 workflow 和 agent 的区别。**

## 关键数据

| 项 | 值 |
|---|---|
| 服务器 | 2 核 / 1736MB / 40GB（Ubuntu 22.04） |
| 内存占用 | 冒险岛 ~500MB + AstrBot ~250MB + MariaDB ~100MB |
| Swap | 6GB（swappiness=60，否则白开） |
| QQ 掉线周期 | ~2 小时（腾讯对协议端的固定配额，改不了） |
