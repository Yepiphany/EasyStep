# 小栗（EasyStep）

小栗是一款帮助初学者熟悉微信常用操作的 iPhone 应用。用户可以在模拟界面中反复练习，遇到困难时通过语音向小栗提问。练习不会联系真实用户，也不会产生交易。

## 练习内容

| 模块 | 练习目标 |
| --- | --- |
| 学会视频通话 | 发起和结束视频通话、切换镜头、重新打开摄像头，也可自由练习 |
| 学会付款 | 掌握扫码付款和出示付款码两种方式，学会核对付款信息 |
| 学会发红包 | 设置金额、编辑祝福语、选择封面并确认发送 |

应用支持放大文字和操作高亮。视频通话练习提供样例画面，部分练习也可使用本机摄像头。

## 语音引导与隐私

在线时，小栗会介绍练习目标和提问方式，根据当前操作提供语音引导和字幕。自由练习中，开场后只在用户提问时回答。连接异常时，用户仍可跟随界面高亮继续练习。

- 在线引导会向语音服务发送当前练习状态。
- 提问录音暂存在内存中，只有用户主动确认后才会发送。请避免在录音中说出个人信息或支付信息。
- 摄像头画面、键盘输入的金额和红包祝福语均留在本机。

## 运行项目

项目使用 Swift 和 SwiftUI 开发，支持 iOS 17.0 及以上版本。在 Xcode 中打开 [EasyStep.xcodeproj](EasyStep.xcodeproj)，选择 `EasyStep` 方案和 iPhone 模拟器即可运行。离线练习无需配置密钥。

### 启用在线语音（可选）

在项目根目录的 `.env` 文件中设置阿里云百炼北京地域的 `QWEN_API_KEY`，然后以 Debug 模式重新构建。该文件已由 Git 忽略。

在线语音通过 WebSocket 接入 `qwen-audio-3.1-realtime-flash`。自动引导、问答和联网测试均会消耗模型额度。

- 模拟器从开发 Mac 读取密钥。真机调试使用构建时申请的[临时凭证](https://help.aliyun.com/zh/model-studio/generate-temporary-api-key)，到期后需重新构建。
- 请勿分发调试包。当前 Release 构建仅提供离线练习。

## 测试与验证

在项目根目录运行以下命令。模拟器测试默认使用 iPhone 17，可通过 `--simulator` 指定其他已安装的机型。

| 命令 | 验证内容 |
| --- | --- |
| `python3 scripts/acceptance.py core` | 使用[练习用例](test-fixtures/cases.json)检查通话状态，并验证付款、红包和语音处理逻辑 |
| `python3 scripts/acceptance.py offline` | 运行离线界面测试 |
| `python3 scripts/acceptance.py online` | 使用合成语音测试在线引导、问答和字幕，需配置密钥 |
| `python3 scripts/acceptance.py archive` | 检查未签名的 iPhone Release 归档、资源和离线配置 |
