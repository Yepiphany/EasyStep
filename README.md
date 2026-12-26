# EasyStep · 小栗语音助手

在 Xcode 中打开 `EasyStep.xcodeproj`，选择 **EasyStep** 和 iPhone 模拟器，以 Debug 运行。在线引导和问答使用阿里云百炼北京地域的 `qwen-audio-3.1-realtime-flash`，通过 WebSocket 连接。项目根目录的 `.env` 需包含 `QWEN_API_KEY`。该文件被 Git 忽略。旧的同济配置只供历史验证工具使用。

## 实时引导

在「给家人看花」和「重新打开画面」中，应用把当前练习步骤、可见控件、镜头方向、模拟声音开关和最后一次操作等状态提供给千问。千问直接生成简短的中文语音和字幕，每次只讲当前一步。说明规则在 `EasyStep/Resources/TutorPrompt.txt`，界面状态在 `EasyStep/Core/TutorContext.swift`。

操作按钮、纠正误点和完成练习均可能触发新请求。快速切换会取消上一步的请求和语音。自由练习仅在用户提问时请求千问。控件高亮和练习进度由应用维护，模型不能更改设备或练习状态。

## 语音提问

1. 在练习中轻点小栗头像，看到绿圈后说话。说完停顿约 3 秒会自动发送，也可以点「说完了」立即发送。单次录音最长 30 秒。
2. 录音时点「取消」或再点头像可放弃录音。约 12 秒没有检测到说话声时，助手会提示重说或打字。麦克风不可用时也可打字，点「发送」即可提交。
3. 语音提问会把本次录音和当前练习状态发给阿里云千问，摄像头画面不会发送。应用只在内存中暂存录音，发送前没有文字过滤，请勿说出个人信息。等待时取消会停止等待，已发送的音频无法撤回。
4. 每次引导或提问使用独立会话。语音提问等千问返回输入转写并通过隐私检查后播放回复。切换步骤、暂停或退到后台会使旧回答失效。播放失败时仍可查看千问生成的字幕。

未配置千问、凭证过期或断网时可手动练习，在线引导和问答不可用。应用没有内置答复或预录引导。网页原型仅演示交互和按钮定位，未连接模型。

## 密钥与费用

- 模拟器 Debug 包仅记录本地配置文件路径，运行时从开发 Mac 读取密钥。请勿分发调试包。
- 真机 Debug 构建通过 Mac 申请最长 30 分钟的[临时凭证](https://help.aliyun.com/zh/model-studio/generate-temporary-api-key)。到期后需重新构建安装。无法获取时保留本机练习。
- Release 和指定 `EASYSTEP_EMBED_KEY=NO` 的构建使用空配置。正式分发前需接入自己的服务端签发短期凭证。
- 自动引导和用户提问都会消耗模型额度。可在[百炼免费额度页面](https://bailian.console.aliyun.com/cn-beijing/costing-balance/free-quota)查看余量并开启「免费额度用完即停」。

## 验证

- `python3 scripts/acceptance.py core` 检查教学状态、文本规则和千问事件处理。
- `python3 scripts/acceptance.py offline` 运行不联网的模拟器测试。
- `python3 scripts/acceptance.py online` 或 Xcode 的 **EasyStep-Online** 方案会触发在线引导，并发送测试文字问题和临时合成的中文提问音频，检查千问语音与字幕。测试不用现场麦克风。
- `python3 scripts/acceptance.py archive` 检查无密钥、无签名的 iPhone 归档。

[实时语音 API 文档](https://help.aliyun.com/zh/model-studio/qwen-audio-realtime-user-guides) · [WebSocket 接入](https://help.aliyun.com/zh/model-studio/audio-realtime-websocket-access)
