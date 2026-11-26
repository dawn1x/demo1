# NapCat 本地部署（Mac + Docker）

QQ 协议端跑在自己电脑上（家庭 IP），机器人逻辑跑在云端 AstrBot。这样既躲开了云服务器 IP 的风控，又不用一直开着服务器。

## 为什么不用云服务器跑 NapCat

| 方案 | 结果 |
|---|---|
| 阿里云 IP + NapCat | 每 2 小时被踢一次（`KickedOffLine 登录已失效`） |
| 家庭 IP + NapCat | 同样会被踢，但风控等级低一些 |

腾讯对第三方协议端设有**固定会话时长（约 2 小时）**，到点作废。这跟配置无关，是封堵机制。

## 架构

```
手机 QQ
   ↓
Mac 上的 NapCat 容器（Rosetta 加速）
   ↓ SSH 隧道 6199
云端 AstrBot（人格 + 表情包 + 搜索 + DeepSeek）
```

## Apple Silicon 关键：开 Rosetta

`mlikiowa/napcat-docker` **只有 amd64 镜像**（官方从未发布 arm64）。在 M 系列芯片上用 QEMU 模拟会：

- 启动 3-5 分钟
- 经常卡死在 QQ 客户端初始化阶段
- 即使起来也慢

开启 Rosetta 后接近原生：

```bash
# 编辑 Docker Desktop 配置
P="$HOME/Library/Group Containers/group.com.docker/settings-store.json"
python3 -c "
import json
d = json.load(open('$P'))
d['UseVirtualizationFrameworkRosetta'] = True
json.dump(d, open('$P','w'), indent=2)
"
docker desktop restart
```

效果：**启动 21-49 秒**，不再卡死。

## 目录结构

```
~/dafeiyu-napcat/
├── config/
│   └── onebot11_<QQ号>.json    # OneBot 配置
├── cache/                       # 二维码等
├── qq/                          # QQ 设备指纹（千万别删！）
├── tunnel.sh                    # SSH 隧道守护
└── watchdog.sh                  # 看门狗
```

## 启动容器

```bash
docker run -d --name napcat-local \
  --platform linux/amd64 \
  --restart unless-stopped \
  -p 127.0.0.1:6099:6099 \
  -e ACCOUNT=<QQ号> \
  -e NAPCAT_UID=0 -e NAPCAT_GID=0 \
  -e WEBUI_TOKEN=<WEBUI_TOKEN> \
  -e TZ=Asia/Shanghai \
  -v "$HOME/dafeiyu-napcat/config:/app/napcat/config" \
  -v "$HOME/dafeiyu-napcat/qq:/app/.config/QQ" \
  -v "$HOME/dafeiyu-napcat/cache:/app/napcat/cache" \
  mlikiowa/napcat-docker:latest
```

## OneBot 配置

`config/onebot11_<QQ号>.json`：

```json
{
  "network": {
    "httpServers": [
      {
        "name": "local-http",
        "enable": true,
        "host": "0.0.0.0",
        "port": 3002,
        "messagePostFormat": "array",
        "token": "<ONEBOT_TOKEN>"
      }
    ],
    "websocketClients": [
      {
        "name": "astrbot",
        "enable": true,
        "url": "ws://host.docker.internal:6199/ws",
        "messagePostFormat": "array",
        "token": "<ONEBOT_TOKEN>"
      }
    ]
  }
}
```

两个要点：

1. **`host.docker.internal`** —— 容器里的 `127.0.0.1` 是容器自己，要连宿主要用这个域名
2. **HTTP 服务要登录后才启动**，登出状态下 3002 不监听

## 发消息（不映射端口也能发）

```bash
# 把 JSON 写到挂载目录
cat > ~/dafeiyu-napcat/cache/msg.json <<'JSON'
{"group_id": 123456789, "message": "你好"}
JSON

# 在容器内调用 API
docker exec napcat-local sh -c \
  'curl -s -X POST http://127.0.0.1:3002/send_group_msg \
   -H "Authorization: Bearer <ONEBOT_TOKEN>" \
   -H "Content-Type: application/json" \
   -d @/app/napcat/cache/msg.json'
```

## SSH 隧道（launchd 守护）

`scripts/tunnel.sh` + `~/Library/LaunchAgents/com.dafeiyu.tunnel.plist`

```bash
launchctl load -w ~/Library/LaunchAgents/com.dafeiyu.tunnel.plist
```

`KeepAlive: true` 保证断线自动重连。

## 看门狗（launchd 定时）

每 2 分钟检查一次，`StartInterval: 120`。

判定逻辑：

```
容器没运行                              → 启动
跑了 >2 分钟 + 没登录 + 无可用二维码     → 重启容器
   + 距上次重启 >10 分钟
```

**注意**：launchd 的 PATH 里没有 `/opt/homebrew/bin`，脚本里必须用 `docker` 的绝对路径，否则会误判「容器不在运行」并反复重启。

## 登录

```bash
open "http://127.0.0.1:6099/webui?token=<WEBUI_TOKEN>"
```

点「扫码登录」→ 手机 QQ 扫。

## 掉线恢复

```
1. 打开上面的 WebUI
2. 点「扫码登录」
3. 手机扫屏幕
```

掉线频率约 **2 小时一次**，这是腾讯的固定配额。

## 踩过的坑

| 现象 | 原因 |
|---|---|
| 启动卡 5 分钟没反应 | QEMU 模拟太慢，开 Rosetta |
| 3002 端口不通 | HTTP 服务登录后才启动 |
| 看门狗反复重启容器 | launchd 里找不到 docker 命令 |
| arm64 镜像拉不到 | 官方只有 amd64，镜像源 403 拦截 |
| 清 `qq/` 目录后要重扫 | 清缓存 = 换新设备，风控分上升 |
