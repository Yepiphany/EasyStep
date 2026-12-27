<p align="center">
  <img src="EasyStep/Assets.xcassets/Brand.imageset/Brand.png" width="96" alt="小栗">
</p>

<h1 align="center">小栗 · EasyStep</h1>

<p align="center">
  一款陪长者练习微信常用操作的 iPhone 应用。<br>
  在模拟界面里反复练习，不会打扰亲友，也不会产生真实交易。
</p>

<p align="center">
  <a href="#快速体验">快速体验</a> ·
  <a href="#从源码运行">从源码运行</a> ·
  <a href="#在线语音">在线语音</a> ·
  <a href="#测试">测试</a>
</p>

<p align="center">
  <a href="docs/screenshots/home.webp"><img src="docs/screenshots/home.webp" width="24%" alt="小栗首页的三类练习"></a>
  <a href="docs/screenshots/video.webp"><img src="docs/screenshots/video.webp" width="24%" alt="视频通话中，小栗回答如何切换镜头"></a>
  <a href="docs/screenshots/payment.webp"><img src="docs/screenshots/payment.webp" width="24%" alt="出示模拟付款码时，小栗提示等待商家扫码"></a>
  <a href="docs/screenshots/packet.webp"><img src="docs/screenshots/packet.webp" width="24%" alt="小栗在聊天界面引导用户找到红包入口"></a>
</p>

<p align="center"><em>截图来自 iPhone 17 模拟器。三张练习截图中的字幕均由小栗实时生成。</em></p>

## 今天想学什么？

- **学会视频通话**　练习发起和挂断通话、切换前后镜头，或在摄像头关闭后重新打开画面。
- **学会付款**　练习扫码付款和出示付款码，学会区分两种方式并核对付款信息。
- **学会发红包**　在聊天中设置红包金额、编辑祝福语、选择封面，核对后再发送。

界面支持放大文字，下一步要用的按钮会高亮显示。开启在线语音后，小栗会介绍练习目标，用语音和字幕讲解当前步骤。遇到困难时，可以随时打断讲解，直接提问。

视频通话中的镜头练习可以使用样例画面或本机摄像头。在**自由练习**中，小栗只做开场介绍，之后由你决定何时提问。

## 快速体验

**[下载模拟器体验版](https://github.com/Yepiphany/EasyStep/releases/latest)** · 适用于搭载 Apple 芯片的 Mac，需要 Xcode 和 iOS 17 或更高版本的 iPhone 模拟器。

解压后，将 `EasyStep.app` 拖入已启动的模拟器，即可离线练习。体验版无法直接安装到 iPhone。如需实时语音引导和问答，请[从源码运行](#从源码运行)并配置在线语音。

## 隐私

- 在线引导会向语音服务发送当前练习状态，例如所在页面和可用控件。
- 提问录音暂存在内存中，只有用户确认后才会发送。请避免在录音中说出个人信息或支付信息。
- 摄像头画面、键盘输入的金额和红包祝福语仅在本机使用。

## 从源码运行

小栗使用 Swift 和 SwiftUI 开发，支持 iOS 17.0 及以上版本。在 Mac 上执行以下命令即可用 Xcode 打开工程。

```sh
git clone https://github.com/Yepiphany/EasyStep.git
cd EasyStep
open EasyStep.xcodeproj
```

在 Xcode 中选择 `EasyStep` 方案和 iPhone 模拟器，按 `⌘R` 运行。离线练习无需配置密钥。

### 在线语音

如需在线语音，在项目根目录的 `.env` 文件中配置阿里云百炼北京地域的 API Key，然后以 Debug 模式重新构建。

```dotenv
QWEN_API_KEY=你的密钥
```

[语音服务](EasyStep/Services/QwenTutor.swift) 通过 WebSocket 调用 `qwen-audio-3.1-realtime-flash`。小栗结合[引导提示词](EasyStep/Resources/TutorPrompt.txt)和[当前练习状态](EasyStep/Core/TutorContext.swift)生成讲解。在线引导、问答和联网测试都会消耗模型额度。

`.env` 已由 Git 忽略，请勿提交密钥或分发调试包。

- **模拟器调试**从开发 Mac 读取密钥。
- **真机调试**使用构建时申请的[临时凭证](https://help.aliyun.com/zh/model-studio/generate-temporary-api-key)，到期后需重新构建。
- **Release 构建**不包含密钥，仅提供离线练习。

## 测试

在项目根目录运行[验证脚本](scripts/acceptance.py)。模拟器测试默认使用 iPhone 17，可用 `--simulator` 指定其他已安装的机型。

| 命令 | 检查内容 |
| --- | --- |
| `python3 scripts/acceptance.py core` | 使用[练习用例](test-fixtures/cases.json)检查通话状态，并验证付款、红包和语音处理逻辑 |
| `python3 scripts/acceptance.py offline` | 运行离线界面测试 |
| `python3 scripts/acceptance.py online` | 使用合成语音验证在线引导、问答和字幕，需要配置密钥 |
| `python3 scripts/acceptance.py archive` | 检查未签名的 iPhone Release 归档、资源和离线配置 |
