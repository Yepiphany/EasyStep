# EasyStep · 自己点一次｜第七阶段 iOS 应用开发与验证

**2026-12-23 · 原生 MVP · iPhone 竖屏 · iOS 17.0 起**

[打开 Xcode 工程](../EasyStep.xcodeproj) · [模拟器截图](./ios-preview/) · [第六阶段 v1.1 原型](./EasyStep-第六阶段信息架构与交互及UI设计.md) · [第五阶段技术验证](./EasyStep-第五阶段技术选型与关键技术可行性验证.md)

![iOS 原生界面总览](./ios-preview/原生界面总览.png)

上图选取两种任务的不同状态，定位摄像头来自恢复挑战，结果页来自切换镜头练习。

## 1. 从哪里开始

打开根目录的 `EasyStep.xcodeproj`，选共享方案 `EasyStep` 和 iPhone 模拟器，按 ⌘R。没有外部 Swift 包依赖。模拟器直接选“用样例画面”，无需相机、联系人、麦克风或网络权限。之前的 `validation/EasyStepLab.xcodeproj` 保留作单项实验。

这堂课让容易忘记步骤、误触后需要家人指导的中老年用户在模拟视频通话中自己练一次。App 不拨号，不接触真实联系人。任务根据镜头方向和用户动作判定，无法判断物品是否真的入镜。

### 先听一句，再自己做

1. 选“给家人看花” → “用样例画面”。点右上小窗放大自己的画面，点头像重听。点右下角双箭头，看到花后再点一次，切回自己。自动指导已播出时，结果为“辅助完成”。
2. 选“我想自己试” → “恢复画面” → “用样例画面”。画面起初关闭，双箭头不可用。只重听目标，自己点摄像头，点双箭头展示杯子，再切回自己，结果为“独立恢复”。
3. 选“再练一次”，长按左上头像约 0.65 秒，选“告诉我点哪里”。摄像头键出现黄圈。完成同样的动作，这次为“辅助完成”。点“记录”比较两次结果。亲友帮忙时可在结果页自报，也可撤销。

**记录列表有练习、统计却显示“暂无记录”是预期行为。** 只有选择“用本机镜头”的 T2 恢复挑战进入统计。分母包括完成、普通退出、挂断及重新开始，排除换目标、设备受限及系统中断。分子为无提示、无人帮忙的完成次数。样例与普通练习只进列表。空历史下在真机分别完成一次辅助和一次独立恢复，应看到合计 1 / 2、首次 0 / 1、重复 1 / 1。

## 2. 交互和教学

| 入口 | 行为 |
|---|---|
| 首页 | “给家人看花”练习前置 → 后置 → 前置。“重新打开画面”先从关闭状态自行恢复。挑战将物品换为书或杯子 |
| 通话 | 点任一视频窗交换大小。麦克风、扬声器模拟通话开关，不改变教学语音。样例可切换背景，真机使用本地色彩滤镜。挂断结束本次尝试，右上加号禁用 |
| 陪练头像 | 自绘矢量头像。点按重听，长按提问，移动超过 8 pt 拖动。蓝环表示播放，绿环表示准备或收音，出现麦克风标记再说话。虚线环表示等待，点头像可取消 |
| 不想说话时 | 首页“设置”打开“长按先显示帮助菜单”。长按后可直接点选、输入问题，或选择语音。首次挑战求助先说明计分。设备不支持本地中文识别时回到点选 |
| 分级帮助 | L1 解释、L2 方向、L3 按钮定位。普通练习的具体指导按 L3 计。播报开始或定位描边出现时记入最高等级。只打开菜单、重听挑战目标或取消提问不扣独立资格 |
| 暂停与恢复 | 左上角暂停，或切后台。停止预览、转动检测、播报、收音及等待，保留进度和已获得的帮助。返回后主动继续。若进程终止，未结束记录下次标为“系统中断” |

### 试一次隐私澄清和在线求助

在“恢复画面”挑战中长按头像，选“自己提问”。点“我不想让她看见我。”并选“在本机回答”。选择“保持关闭”后，不引导用户开画面。需要恢复时长按选“继续原任务”。

重新开始挑战，选“想给家人看花，怎么黑了？”。核对文字和当前练习状态后再点“确认发送”。预期意图为 `show_item`，由本机结合当前画面生成一句讲解。模型没有硬件控制权。断网、超时、响应格式或语义异常时自动提供固定问题。在等待时自己恢复画面，旧回答应失效，完成后仍能保留独立资格。

![问题核对、联网回退、练习记录和大字显示](./ios-preview/求助与记录.png)

## 3. 工程与数据边界

| 文件 | 职责 |
|---|---|
| [Practice.swift](../EasyStep/Practice.swift) · [Lesson.swift](../EasyStep/Core/Lesson.swift) | 主线程更新页面、练习状态与提示。确认视频帧后提交动作。过滤 380 毫秒内的同键连点，按尝试结算 |
| [Views](../EasyStep/Views/) | 首页、全屏模拟通话、结果、记录、帮助弹层、手势与光环。支持大字、减少动态效果、辅助标签与自定义操作 |
| [Classifier.swift](../EasyStep/Services/Classifier.swift) · [分类提示词](../EasyStep/Resources/IntentPrompt.txt) | URLSession 临时会话、拒绝重定向、5 秒时限、12 个意图、本地格式和状态检查。取消或状态改变后使请求编号失效 |
| [Capture.swift](../EasyStep/Services/Capture.swift) · [Stability.swift](../EasyStep/Core/Stability.swift) | AVFoundation 相机串行队列、Core Image 帧转换、丢弃积压帧。独立运动队列读取 Core Motion 角速度 |
| [Voice.swift](../EasyStep/Services/Voice.swift) | 串行切换音频会话。47 条内置中文音频，缺失时尝试系统合成。Speech 仅允许设备端识别，收音与朗读互斥 |
| [LessonStore.swift](../EasyStep/Services/LessonStore.swift) | SwiftData 以尝试 ID 保存任务、来源、操作、帮助等级、时间和结果。清空前确认。朗读、大字和菜单偏好由 UserDefaults 保存 |

**个人构建内含可提取的 API 密钥。** 按个人演示配置，[构建脚本](../scripts/bundle-config.sh)从根目录 `.env` 仅读取 `TONGJI_API_KEY` 这一行，写入安装包的 `.env`。默认 Debug 和 Release 均启用。不要分享根目录配置、个人安装包、含密钥的归档或构建目录。分享前用 `EASYSTEP_EMBED_KEY=NO` 重新构建并检查新包。如需多人使用在线服务，应将鉴权移到受控服务端。

同济 Chat Completions 地址为 `https://agi.tongji.edu.cn/v1/chat/completions`，模型为 `DeepSeek-V4.1-Flash`，使用 `thinking.type=disabled` 和 `reasoning_effort=none`。只在用户确认后发送问题、任务、画面状态、模拟静音、最近动作、求助级别六个字段，以及固定分类指令和模型参数。120 字上限和号码、邮箱等规则只能拦截部分隐私信息。录音、视频、运动数据、练习历史不进入模型请求，问题原文不写入练习记录。

## 4. 验证结果

**联调更新 · 2026-12-23 19:03**　此前的 HTTP 403 来自 Mac 上的手动公共 DNS。恢复 Wi-Fi 自动 DNS 后，同一台 Mac 使用模拟器安装包中的配置向 https://agi.tongji.edu.cn/v1/chat/completions 发送合成问题，返回 HTTP 200，模型响应严格匹配 {"intent":"show_item"}。这次探针没有改动工程，也没有输出密钥。页面级 testOnline 仍需通过 Xcode 测试运行器注入在线开关后单独复测。

开发环境为 Apple Silicon Mac、Xcode 27.2、iPhone 17 模拟器。iOS 17 为部署下限，本轮未在该版本系统上运行。原型的浏览器测试、第五阶段实验和第七阶段原生测试分别计数。

| 课程要求 | 本轮实际验证 | 仍需验证 |
|---|---|---|
| b · AI | 接入同济，验证 18 个合成输入与预期标签在本地兼容、22 项模拟返回及过期处理。恢复 Wi-Fi 自动 DNS 后，使用与 App 相同的地址、模型、密钥和请求内容实测 HTTP 200，并严格返回 show_item | 仍需在 App 页面内形成一次在线回归记录。第五阶段 [Mac 端 18/18](../validation/evidence/mac-tongji-no-think.json) 代表独立客户端批量实测 |
| c · 两种传感器 | 相机和 Core Motion 已编译。对实际使用的计算代码注入低速、中速、高速和采样中断，4 项通过 | 同一台真机并行采集、方向和镜像、转动反馈阈值、停止后无新数据 |
| d · 多线程和网络 | 真实 HTTPS 请求在 DNS 修正后成功返回，并保留 5 秒超时、取消和过期回退。另用 6 秒模拟响应验证超时后继续练习仍判为独立恢复 | 成功在线响应与真机预览、收音的并行表现 |
| e · 图像与音频 | 实际界面可切换插画、交换大小窗、关开画面、重播和暂停。构建包包含 47 条中文音频 | 真机前后镜头首帧、麦克风和本地中文转写、语音听感、来电中断恢复 |

[核心检查脚本](../scripts/CheckCore.swift)读取[第四阶段合成用例](./easystep-ai/cases.json)，24 条任务轨迹均通过。另核对 2 / 5 统计、首次 1 / 1、重复 1 / 4、序列化、六字段限制、号码过滤和非法响应。此处的意图检查用预期标签作为输入，不代表模型准确率。任务轨迹里的并发事件以已确认动作建模，实际等待、超时和取消由界面测试另验。

[原生回归](../EasyStepTests/EasyStepTests.swift)使用 Debug 隔离配置。常规用例用内存数据库，跨进程用例使用独立命名的临时库，均不清除日常练习。在线用例需要向测试运行器注入 EASYSTEP_CHECK_ONLINE=1，否则会按设计跳过。

**最后一轮离线界面回归通过 5 / 5，失败 0 项。** DNS 修正后，同一 App 配置的独立 HTTPS 探针已返回 HTTP 200 和 show_item。App 页面级在线用例尚未计入 5 / 5，因为本轮测试运行器没有注入在线开关。

| XCTest 用例 | 已复核的结果 |
|---|---|
| testGuided | 大小窗互换、切后置、关开画面、辅助完成、暂停与挂断 |
| testIndependentAndAssisted | 重听目标保留独立资格，自报帮助可撤销，定位后按辅助结算，清空需要确认 |
| testPersistence | 重启保留已挂断记录，未结束的尝试转为系统中断，清空后重启仍为空 |
| testPrivacyAndFallback | 保持关闭、固定问题、重新开始、换目标和大字开关。检查开关值和标题实际高度 |
| testTimeoutAndStaleAnswer | 超时出现固定菜单，再次发送后自行开画面，迟到结果未影响独立评分 |

两份构建均经过[资源检查](../scripts/check-bundle.py)。模拟器 Debug 包仅带指定的个人配置项，未签名 iPhone arm64 Release 包以 `EASYSTEP_EMBED_KEY=NO` 构建，配置文件为空。两者都有四项权限用途说明、插画、分类提示词与 47 条音频。两份构建都保存在本机临时目录，工作区仅保留工程、资源与截图。

## 5. 复测命令

从工程根目录执行。核心检查只需 Swift，原生回归需要安装对应的 iOS 模拟器。

```sh
D=$(mktemp -d)
swiftc EasyStep/Core/*.swift scripts/CheckCore.swift -o "$D/core"
"$D/core"

xcodebuild -project EasyStep.xcodeproj -scheme EasyStep -configuration Debug \
  -derivedDataPath "$D/build" -destination 'platform=iOS Simulator,name=iPhone 17' \
  -parallel-testing-enabled NO test
```

同济联调仅发送界面内置的合成问句，测试期望 show_item，且画面保持关闭。使用个人配置，并先确认 Wi-Fi DNS 处于自动状态。当前测试代码读取 EASYSTEP_CHECK_ONLINE，该变量需要加入 Xcode Test Action 的 Environment Variables。若未注入，testOnline 会主动跳过。

~~~sh
EASYSTEP_CHECK_ONLINE=1 xcodebuild -project EasyStep.xcodeproj \
  -scheme EasyStep -configuration Debug -derivedDataPath "$D/build" \
  -destination 'platform=iOS Simulator,name=iPhone 17' -parallel-testing-enabled NO \
  -only-testing:EasyStepTests/EasyStepTests/testOnline test
~~~

若命令行环境没有传入测试运行器，请在 Xcode 的 Scheme → Test → Arguments → Environment Variables 中添加 EASYSTEP_CHECK_ONLINE，值设为 1，再执行 testOnline。

以下命令可复核无密钥的 iPhone 编译产物。它没有开发签名，无法直接安装。检查脚本仅报告项目配置和资源检查结果。

```sh
xcodebuild -project EasyStep.xcodeproj -scheme EasyStep -configuration Release \
  -derivedDataPath "$D/build" -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO EASYSTEP_EMBED_KEY=NO build
python3 scripts/check-bundle.py "$D/build/Build/Products/Release-iphoneos/EasyStep.app" offline
```

## 6. 真机复测清单

在 Xcode 中为 EasyStep 选择可用的开发团队和受信任 iPhone，若签名要求则改用自己的唯一 Bundle ID。首次权限逐项按需申请。此前未提供可用的开发签名与设备，本轮未安装真机包。

- [ ] **相机**　普通练习选“重新打开画面” → “用本机镜头”。开画面前无预览，打开后为前置，切至后置。关闭再打开应保留后置和模拟静音。切换失败不推进，故障时能重试或用样例另开一次。
- [ ] **双传感器**　在普通练习的真实后置画面长按头像，点“查看手机转动”。放稳、轻转、再放稳，观察文字变化。Debug 可在调试器查看 `Preview.deliveredFrames` 和 `deliveredMotionSamples`，确认同时增长。关闭检测只停运动，关画面或暂停后两项均停止。挑战和样例隐藏此入口。
- [ ] **转动含义**　目标频率 20 Hz，最近 10 个样本取角速度均方根。小于 0.15 rad/s 为较小，大于 0.55 rad/s 为正在转动。时间间隔超过 0.25 秒重建窗口。这组阈值待校准，仅反映转动，不能证明画面清晰或对准物品。
- [ ] **语音**　长按头像，麦克风标记出现后问“请告诉我点哪里”。核实黄圈与当前步骤相符。另测拒权、取消、未听清、打断重播、退后台停止收音，验证固定帮助随时可用。
- [ ] **联网**　先确认 Wi-Fi 使用自动 DNS。用上文合成问句确认 App 页面内成功分类，接着复测等待中自行打开画面、点头像取消、断网和重新开始。不可播放过期回答或把未获得的帮助算入结果。当前已完成独立 HTTP 200 探针，页面级联调仍待补记。
- [ ] **可访问性**　在小屏、系统大字、VoiceOver、减少动态效果和明暗变化的真机画面下检查读屏顺序、焦点和按钮对比度。

本阶段未进行用户访谈、操作观察或学习效果研究。上述结果仅说明软件行为。
