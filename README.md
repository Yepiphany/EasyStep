# EasyStep · 小栗语音助手

在 Xcode 中打开 `EasyStep.xcodeproj`，选择 **EasyStep** 和 iPhone 模拟器，以 Debug 运行。在线问答使用阿里云百炼北京地域的 `qwen-audio-3.1-realtime-flash`，通过 WebSocket 连接。项目根目录的 `.env` 需包含 `QWEN_API_KEY`。该文件被 Git 忽略。旧的同济配置只供历史验证工具使用。

## 语音提问

1. 在练习中轻点小栗头像，看到绿圈后说话。说完停顿约 3 秒会自动发送，也可以点「说完了」立即发送。单次录音最长 30 秒。
2. 录音时点「取消」或再点头像可放弃录音。约 12 秒没有检测到说话声时，助手会提示重说或打字。麦克风不可用时也可打字，点「发送」即可提交。
3. 语音提问会把本次录音和当前练习状态发给阿里云千问，摄像头画面不会发送。应用只在内存中暂存录音，发送前没有文字过滤，请勿说出个人信息。等待时取消会停止等待，已发送的音频无法撤回。
4. 每次提问单独建立会话。千问返回语音转写和意图，应用根据当前步骤选择提示，再请千问读出这句话。朗读音频和字幕校验通过后播放，否则使用本机提示音。切换步骤、暂停或退到后台会使旧回答失效。

未配置千问或凭证过期时不启动录音，仍可使用练习引导和「下一步」等文字口令。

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
