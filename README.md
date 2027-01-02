# echo · 英语发音练习

一个按钮的英语发音练习 app：**按住**录音，**松开**结束，**轻点**播放。原生 iOS（UIKit + AVFoundation），界面按 `UI/index.html` 设计稿实现。

## 运行

```bash
open Echo.xcodeproj      # 选择 iPhone 模拟器或真机，⌘R
```

- iOS 17+，iPhone / iPad 均可。
- 第一次按住会请求麦克风权限；模拟器使用 Mac 的麦克风。

## 交互与状态机

状态机与设计稿原型中的 JS 一一对应（`PracticeState.swift`）：

```
idle ──按住─▶ arming ──200ms─▶ starting ──麦克风就绪─▶ recording
                  │                                          │
                  └─<200ms 松开 = 轻点                      松开 / 45s 上限
                                                             ▼
idle/ready ◀─轻点───────── playing ◀─轻点───────── ready ◀─ stopping
```

- 松开后录音保存，并**自动播放一次**；之后轻点可再听，播放中轻点则暂停（保留位置，再轻点从暂停处继续）。
- 播放进度条可拖动定位；波形上的播放头跟随，Voice Over 下为可调节元素。
- 说话按钮右侧的 **A→B** 按钮：点一下在当前播放头位置标记复读起点，再点一下标记终点（终点早于起点会自动交换）。暂停时第三次点击开始循环复读；播放中设好终点会**立即**开始复读。复读中再点一次（或轻点说话按钮）停止并保留区间，长按 A→B 清除区间，重新录音也会清空。进度条上会标出区间，区间设好后可以直接拖动 A、B 标记调整位置。
- 状态卡片在所有状态下高度一致，时间读数固定在右上角，录音/播放切换时布局不跳动。
- 按住期间替换上一段录音；录音短于 0.3s 则丢弃并保留上一段。
- 麦克风权限被拒、音频中断（来电）、退后台、拔耳机等都有对应处理。

## 结构

```
Echo/
  App/                     AppDelegate、SceneDelegate（强制深色外观）
  Design/                  设计 token（DesignTokens.swift）、品牌标记、矢量图标、样式扩展
  Features/Practice/
    PracticeState.swift    状态机与各状态文案 / 颜色（移植自 CSS `[data-state]`）
    PracticeViewController 屏幕布局 + 状态机逻辑
    StageView              状态卡片：状态点、计时器、波形、播放进度
    WaveformView           30 条柱：静态包络 / 录音时实时电平 / 录完后 RMS 包络 + 播放头
    PushToTalkButton       按住说话按钮（UIControl 追踪触摸）+ 呼吸光环 HaloView
  Audio/                   AVAudioSession、AVAudioRecorder、AVAudioPlayer、RMS 包络计算
  Support/                 触感反馈、时间格式
  Resources/               App 图标、强调色、启动屏背景色
EchoUITests/               端到端 UI 测试（轻点 → 按住录音 → 播放 → 播放结束）
Scripts/MakeAppIcon.swift  生成 App 图标
```

波形的数据来源：录音时是真实麦克风电平（滚动显示最近一秒）；录完后读取音频文件计算 30 个 RMS bin，播放时按进度点亮。

## 设计走查

Debug 构建支持直接进入某个状态截图（不需要真的录音）：

```bash
xcrun simctl launch booted app.echo.ios -echo-preview recording   # ready | playing | repeat | error
```

## 测试

```bash
xcodebuild test -project Echo.xcodeproj -scheme Echo \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

## 图标

```bash
swift Scripts/MakeAppIcon.swift Echo/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png
```
