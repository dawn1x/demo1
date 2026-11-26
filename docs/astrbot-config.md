# AstrBot 配置记录

v4.29.4，从源码安装（Docker Hub 拉取在这个网络下会卡死）。

## 安装

```bash
cd /opt
git clone --depth 1 https://github.com/AstrBotDevs/AstrBot.git astrbot-src
python3 -m venv /opt/astrbot-venv
/opt/astrbot-venv/bin/pip install -r astrbot-src/requirements.txt
```

- WebUI: `6185`
- aiocqhttp 反向 WS: `6199`

## 配置文件

**主配置**：`data/cmd_config.json`（**UTF-8 带 BOM**，读取要 `encoding="utf-8-sig"`）

**数据库**：`data/data_v4.db`（SQLite，人格、会话都存在这）

## 提供商配置：三个必须踩的坑

```json
{
  "provider_sources": [{
    "id": "deepseek",
    "type": "openai_chat_completion",
    "provider": "deepseek",
    "api_base": "https://api.deepseek.com/v1",
    "key": ["sk-xxx"],
    "timeout": 120
  }],
  "provider": [{
    "id": "deepseek-chat",
    "type": "openai_chat_completion",
    "provider_source_id": "deepseek",
    "model": "deepseek-chat",
    "enable": true
  }]
}
```

### 坑 1：字段名是 `api_base` 不是 `base_url`

源码里：

```python
base_url=provider_config.get("api_base") or None
```

写 `base_url` 会导致 provider 加载失败，报 `Must provide one of the base_url or azure_endpoint`。

### 坑 2：不能有 `api_version` 字段

```python
if "api_version" in provider_config:
    # 走 Azure 分支！
    self.client = AsyncAzureOpenAI(...)
```

即使值是空字符串也会命中。删掉这个 key。

### 坑 3：`key` 必须是数组

```python
self.api_keys = super().get_keys()
self.chosen_api_key = self.api_keys[0] if len(self.api_keys) > 0 else None
```

传字符串会拿不到 key，报 `401 Authentication Fails (missing key)`。

## 人格

存在 `data_v4.db` 的 `personas` 表：

```sql
SELECT persona_id, system_prompt FROM personas WHERE persona_id = 'default';
UPDATE personas SET system_prompt = ? WHERE persona_id = 'default';
```

人格内容见 `qq-bot/persona_astrbot.txt`。

## 唤醒词（群聊）

**顶层**配置，不是 `platform_settings` 里：

```json
{
  "wake_prefix": ["/", "大肥鱼", "牢鱼", "肥鱼"]
}
```

放错位置会在重启时被重置为默认值 `["/"]`。

## 插件

放在 `data/plugins/astrbot_plugin_xxx/`，需要 `main.py` + `metadata.yaml`。

### 自研插件

| 插件 | 工具 | 作用 |
|---|---|---|
| `dafeiyu_meme` | `send_meme` | 从本地表情包库发图 |
| | `search_meme` | 百度图片搜梗图 |
| `dafeiyu_search` | `web_search` | 联网搜索（360 → 百度 → 搜狗） |
| `dafeiyu_pace` | — | 拟人化延迟 + 限速 |

### 搜索引擎选型（实测）

| 引擎 | 结果 |
|---|---|
| **Bing (cn)** | 中文理解差，「英雄联盟 S16 冠军」返回「英雄」词条和电影 |
| **百度** | 结果最好，但反爬严重（几次后返回 2.6KB 验证页） |
| **搜狗** | 被拦（3.8KB） |
| **360 (so.com)** | ✅ 稳定，483KB 正常返回 |

所以顺序是 **360 → 百度 → 搜狗**，谁通用谁。

### 表情包

- 资源：[blue-fat-fish-meme-pack](https://github.com/anka-afk/blue-fat-fish-meme-pack)（157 张动态 GIF，15 类）
- 管理器：`astrbot_plugin_meme_manager` **v4.15.5**（v5.x 要求 Python 3.12，服务器是 3.10 装不上）
- **图片必须压缩到 1.5MB 以内**，否则 QQ 传不上去

压缩脚本（PIL，240px 宽 / 128 色）：

```python
from PIL import Image, ImageSequence

def compress(src, dst, width=240, colors=128):
    im = Image.open(src)
    frames, durations = [], []
    for frame in ImageSequence.Iterator(im):
        durations.append(frame.info.get("duration", 80) or 80)
        f = frame.convert("RGBA")
        w, h = f.size
        if w > width:
            f = f.resize((width, int(h * width / w)), Image.LANCZOS)
        frames.append(f.convert("P", palette=Image.ADAPTIVE, colors=colors))
    frames[0].save(dst, save_all=True, append_images=frames[1:],
                   duration=durations, loop=0, optimize=True)
```

### 拟人化延迟

`on_decorating_result` 钩子里 sleep：

```python
@filter.on_decorating_result()
async def slow_down(self, event: AstrMessageEvent):
    text_len = len(event.get_result().get_plain_text() or "")
    delay = min(6.0, max(1.2, text_len * 0.09)) + random.uniform(0.8, 2.5)
    if len(self._sent_at) >= 3:      # 一分钟内已回 3 条
        delay += random.uniform(6, 12)
    await asyncio.sleep(delay)
```

秒回是最明显的机器人特征。

## 分段回复

默认开启会把每句话拆成单独消息，看起来像刷屏。关掉：

```json
{
  "platform_settings": {
    "segmented_reply": { "enable": false }
  }
}
```

## 坑：清空会话历史

`data_v4.db` 的 `conversations` 表存群聊历史。如果机器人「学坏了」（比如一直说「我发不出来」），删掉对应行就行：

```sql
DELETE FROM conversations WHERE user_id LIKE '%<群号>%';
```

## 文档里没写但很坑的

- WebUI 的 SPA 忽略合成点击事件（JS `element.click()` 无效），自动化只能靠 `?token=` 登录
- 重启 AstrBot 不会清空 `conversations`（持久化在磁盘）
