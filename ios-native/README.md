# 同频 · iOS 原生端（SwiftUI + MapKit）

纯原生：SwiftUI 界面、MapKit 地图、CoreLocation 后台定位、URLSession + SSE 实时同步。
和安卓端连同一个后端，账号、配对码、消息、报备全部互通。

## 一、为什么这里没编译

iOS 只能在 macOS 上用 Xcode 编译，Windows 上没有任何办法出 ipa。
**源码是完整可编译的，但没在这台机器上验证过**——第一次在 Mac 上打开如果有报错，多半是 Xcode 版本或签名配置，改起来很快。

## 二、Mac 上的三步

```bash
# 1. 装项目生成器
brew install xcodegen

# 2. 生成 Xcode 工程
cd ios-native
xcodegen generate

# 3. 打开
open Tongpin.xcodeproj
```

然后在 Xcode 里：

1. 选中 Tongpin target › Signing & Capabilities，选你的 Apple ID Team（免费账号也行，7 天有效）。
2. 连上 iPhone，选设备，⌘R 运行。
3. 首次启动会申请定位权限，选「始终允许」，后台共享才会生效。

不想装 XcodeGen 也行：Xcode 新建一个 App 工程（Interface: SwiftUI，Language: Swift），把 `Tongpin/` 下的 .swift 全部拖进去，再按下面第 3 节改 Info.plist。

## 三、Info.plist 必须有的三项

| Key | 值 |
| --- | --- |
| `NSLocationWhenInUseUsageDescription` | 同频需要你的位置，用来和对方互相查看，并在进出常去地点时自动报备。 |
| `NSLocationAlwaysAndWhenInUseUsageDescription` | 同频需要在后台持续获取位置，才能让对方随时看到你在哪、是否安全到家。 |
| `UIBackgroundModes` | `location` |

`project.yml` 里已经写好了，用 XcodeGen 生成会自动带上。

## 四、代码结构

```
Tongpin/
├── TongpinApp.swift      # 入口、根视图、TabView
├── Models.swift          # 与后端 JSON 对应的模型 + 距离计算
├── ApiClient.swift       # URLSession 请求 + SSE 长连接
├── AppModel.swift        # 全局状态：登录、状态轮询、消息、求助
├── LocationManager.swift # CoreLocation 后台定位，10 秒上报一次
├── AuthView.swift        # 登录/注册（含服务器地址）
├── MapScreen.swift       # MapKit 地图 + 轨迹 + 围栏圈 + 距离
├── Screens.swift         # 报备、消息、我的
└── Assets.xcassets       # 图标
```

## 五、和安卓端的一致性

两端用的是同一套接口，所以：

- 安卓注册的账号，iOS 能直接登录
- 配对码通用，一端输入另一端的码即可
- 位置、报备、消息、求助实时互达（都走 SSE）
- 数据结构完全一样，后端不用改一行

## 六、上架前

- 需要 Apple Developer 账号（$99/年）才能上架；真机自用免费账号就够
- App Store 审核对「位置共享」类应用会重点问：双方是否都知情同意、能否随时关闭、数据存哪
- 隐私清单（Privacy Manifest）要声明位置与设备标识的用途，Xcode 15 起必须
- 中国大陆区上架同样需要软著和 APP 备案
