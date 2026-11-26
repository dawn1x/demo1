# 冒险岛 v83 服务端部署记录

在 2 核 1736MB 的阿里云 ECS（Ubuntu 22.04）上跑 HeavenMS v83 单机/小团体服。

## 前置：内存与交换

物理内存 1.7G 跑 Java 服务端 + MariaDB 不够，必须开 swap。

```bash
# 关键：swappiness 默认是 0，等于白开
sysctl -w vm.swappiness=60
echo "vm.swappiness=60" >> /etc/sysctl.conf

# 追加 4G swap（已有 2G）
fallocate -l 4G /swapfile2
chmod 600 /swapfile2
mkswap /swapfile2
swapon /swapfile2
echo "/swapfile2 none swap sw 0 0" >> /etc/fstab
```

## 装环境

```bash
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y openjdk-11-jdk maven mariadb-server p7zip-full
```

## 拉服务端源码

```bash
cd /opt
git clone --depth 1 https://github.com/ronancpl/HeavenMS.git heavenms
```

仓库结构说明：

- `src/` — Java 源码（816 个文件）
- `cores/` — 依赖 jar（mina、mysql-connector、yamlbeans 等）
- `wz/` — **服务端用的 XML 解包数据**（9286 个 .img.xml，575MB）
- `sql/` — 三个建库脚本
- `config.yaml` — 主配置
- **没有 build.xml**（原项目用 Docker 构建，`linux-compile.sh` 里的 ant 参数是过时的）

## 编译（不用 ant，直接 javac）

```bash
cd /opt/heavenms
mkdir -p dist
find src -name "*.java" | sort > /tmp/ms_sources.txt
javac -J-Xmx700m -encoding UTF-8 -nowarn -cp "cores/*" -d dist @/tmp/ms_sources.txt
# 结果：1129 个 .class
```

## 数据库

```bash
mariadb -e "CREATE DATABASE IF NOT EXISTS heavenms CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS 'heavenms'@'localhost' IDENTIFIED BY '<DB_PASSWORD>';
GRANT ALL PRIVILEGES ON heavenms.* TO 'heavenms'@'localhost';
FLUSH PRIVILEGES;"

mariadb heavenms < sql/db_database.sql
mariadb heavenms < sql/db_drops.sql
mariadb heavenms < sql/shopupdate.sql
# 共 74 张表
```

## 改配置（config.yaml）

```yaml
server:
  HOST: <SERVER_IP>            # 必须填公网 IP，这是发给客户端的频道地址
  LOCALSERVER: false           # 见下方「坑」
  USE_IP_VALIDATION: false
database:
  DB_URL: "jdbc:mysql://localhost:3306/heavenms"
  DB_USER: "heavenms"
  DB_PASS: "<DB_PASSWORD>"
```

### 坑：LOCALSERVER

`LoginPasswordHandler` 里有这段逻辑：

```java
if (USE_IP_VALIDATION) {
    if (remoteHost.startsWith("127.")) {
        if (!LOCALSERVER) → 登录失败(13)
    } else {
        if (LOCALSERVER) → 登录失败(13)   // 非本地 IP 被拒
    }
}
```

默认 `LOCALSERVER: true`，从外网连会被**直接拒绝**。必须改成 `false`。

## 启动

```bash
cat > /opt/heavenms/start.sh <<'SH'
#!/bin/bash
cd /opt/heavenms
export CLASSPATH=".:dist:cores/*"
exec java -Xms256m -Xmx650m -XX:+UseSerialGC -Dwzpath=wz/ net.server.Server
SH
chmod +x start.sh

nohup ./start.sh > server.log 2>&1 &
```

堆内存 650m 足够单人玩（实际占用约 500MB）。不要用 `linux-launch.sh` 里的 `-Xmx2048m`，1.7G 机器会 OOM。

日志里出现这些就成功了：

```
Finished loading world 0
Listening on port 8484
HeavenMS is now online.
```

## 端口

| 端口 | 用途 |
|---|---|
| 8484 | 登录服务器 |
| 7575-7577 | 频道服务器 |

阿里云安全组需要放行（TCP）。

## 验证服务端是否正常

v83 客户端连上后会先发一个版本号字节 `0x53`，服务端回应 14 字节的登录包：

```python
import socket
s = socket.create_connection(("<SERVER_IP>", 8484), timeout=8)
s.sendall(bytes([0x53]))
data = s.recv(16)
# 期望: 0e 00 53 00 01 00 ...  （0x0e = 包长, 0x0053 = 版本 83）
```

## 客户端

**推荐用北斗客户端**（自带 `config.ini`，可直连，无需端口转发）：

```
https://github.com/BeiDouMS/BeiDou-Server/releases/download/1.12/BeiDou-ClientV17.7z
```

1.9GB，解压后编辑 `config.ini`：

```ini
;服务器地址
ServerIP_Address=<SERVER_IP>
serverIP_Port=8484
```

然后双击 `BeiDou.exe`，账号密码随便输（6 位以上，自动注册）。

### 备选：英文 Cosmic 客户端

```
https://media.githubusercontent.com/media/P0nk/Cosmic-client/main/MapleGlobal-v83-setup.exe
```

这个是 **localhost 补丁版**，加壳改不了 IP，必须配合端口转发：

```cmd
netsh interface portproxy add v4tov4 listenaddress=127.0.0.1 listenport=8484 connectaddress=<SERVER_IP> connectport=8484
```

## 内存占用参考

| 组件 | 内存 |
|---|---|
| Java 服务端 | ~365-500MB |
| MariaDB | ~100MB |
| 系统 | ~200MB |
| **合计** | **~700MB** |

Swap 会被吃掉几百 MB，属于正常现象。
