# EasyStep · 小栗语音助手

在 Xcode 中打开 `EasyStep.xcodeproj`，选择 **EasyStep** 和 iPhone 模拟器，以 Debug 运行。在线问答使用阿里云百炼北京地域的 `qwen-audio-3.1-realtime-flash`，通过 WebSocket 连接。项目根目录的 `.env` 需包含 `QWEN_API_KEY`。该文件被 Git 忽略。旧的同济配置只供历史验证工具使用。

## 体验两种提问方式

1. 在首页打开「设置」。
2. 默认使用本机转写。轻点小栗头像后说话，常用口令在本机处理。其他问题核对后点「确认发送」，只发送文字和练习状态。语音识别不可用时可以打字。
3. 打开「千问语音提问」后，轻点头像并说出问题。点「说完了」或停顿约三秒，核对页可以试听、重录、改用文字或取消。只有点「发送语音」才会把这段录音和练习状态发给千问。录音发送前没有本机文字过滤，请勿说出个人信息。
4. 等待时点「取消」或点头像可结束请求。切换练习步骤、暂停或退到后台会使旧回答失效。摄像头画面始终留在设备上。

两种在线路径都由千问识别意图。本机校验意图并按当前步骤选择提示，再请千问读出这句话。音频和对应字幕收齐且校验通过后播放，否则使用本机提示音。助手没有操作摄像头、麦克风或拨号的权限。语音请求按单次录音确认，每次独立建立会话。

## 密钥与费用

- 模拟器 Debug 包仅记录本地配置文件路径，运行时从开发 Mac 读取密钥。请勿分发调试包。
- 真机 Debug 构建通过 Mac 申请最长 30 分钟的[临时凭证](https://help.aliyun.com/zh/model-studio/generate-temporary-api-key)。到期后需重新构建安装。无法获取时保留本机练习。
- Release 和指定 `EASYSTEP_EMBED_KEY=NO` 的构建使用空配置。正式分发前需接入自己的服务端签发短期凭证。
- 在线调用会消耗模型额度。可在[百炼免费额度页面](https://bailian.console.aliyun.com/cn-beijing/costing-balance/free-quota)查看余量并开启「免费额度用完即停」。

## 验证

- `python3 scripts/acceptance.py core` 检查教学状态、文本规则和千问事件处理。
- `python3 scripts/acceptance.py offline` 运行不联网的模拟器测试。
- `python3 scripts/acceptance.py online` 或 Xcode 的 **EasyStep-Online** 方案会发送一条合成文字问题和一段应用自带的中文样例音频，检查真实模型返回。测试不用现场麦克风。
- `python3 scripts/acceptance.py archive` 检查无密钥、无签名的 iPhone 归档。

[实时语音 API 文档](https://help.aliyun.com/zh/model-studio/qwen-audio-realtime-user-guides) · [WebSocket 接入](https://help.aliyun.com/zh/model-studio/audio-realtime-websocket-access)
