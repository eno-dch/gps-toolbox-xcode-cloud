# GPS Toolbox

面向 iPhone 和 iPad 的原生 GPS 测速仪表。最低系统为 iOS / iPadOS 27.0，使用 SwiftUI、Core Location、Core Motion、Swift Charts、WidgetKit 和 ActivityKit。应用无需账号、网络服务或第三方依赖，包含的行程记录保存在本机。

## 使用

- **仪表**以大数字显示实时速度，常用读数、定位详情和设备传感器在同一页。显示最高与平均速度、定位精度、MSL 海拔、经纬度、指南针方位、行进方向、俯仰、横滚、磁场、线性加速度、电量、速度和垂直误差、上次定位时间和首次定位耗时。指南针显示设备方位，有效的真北航点用绿色圆点标示。iPhone 导航在底部，iPad 导航在顶部。
- **全屏测速**从仪表右上角开启。汽车、高铁、新干线、飞机各有初始量程，并随实际速度扩展。可控制屏幕常亮，可在全屏内开始或结束行程。
- **行程**支持锁屏后继续记录。结束后可查看速度曲线，生成 CSV 并通过系统分享面板存入「文件」。CSV 使用 UTC 时间，速度使用 m/s，位置和误差使用十进制度及米，缺失值留空。系统模拟定位会标记在仪表和 CSV 中。
- **工具**支持真北和磁北、水平仪及本地航点。开始行程时尝试启动锁屏实时活动和灵动岛显示。更新受系统调度，点按活动可返回全屏测速。

实时定位数据保留 10 秒。超时后清空实时读数，保留最近定位时间及历史统计。平均速度在相邻有效样本之间按时间加权，速度曲线也会在样本缺失或超过 10 秒的间隔处断开。行程异常中止时，下次启动会恢复已写入的点。未记录行程时，仪表显示当前应用会话的统计。

iOS 的公开接口不提供实测卫星列表、参与定位的数量、频段、仰角、方位及信号强度，也不提供环境照度、电池温度及电压。仪表在对应分组显示说明。定位依赖设备硬件、授权与环境。Wi‑Fi 版 iPad 的硬件能力请参照具体机型规格。[Apple iPad 技术规格](https://www.apple.com/ipad-11/specs/)

## 构建与测试

在装有 iOS 27 SDK 的 macOS 上打开 `GPSToolbox.xcodeproj`。共享方案为 `GPSToolbox`。可在 Xcode 的设备目的地中选择 iPhone 或 iPad 模拟器。工程包含 App、实时活动扩展、核心单元测试和界面冒烟测试。

```sh
swift test
xcrun simctl list devices booted
xcodebuild test -project GPSToolbox.xcodeproj -scheme GPSToolbox \
  -destination 'platform=iOS Simulator,id=SIMULATOR_UDID'
```

Apple 的签名和导出适用于已注册的测试设备。先在 Xcode 登录开发团队，准备 iPhone 或 iPad 的设备注册，并在设备上启用开发者模式。脚本使用自动签名，也会为扩展派生对应的 Bundle ID。

```sh
./Scripts/build-ipa.sh YOUR_TEAM_ID com.example.gpstoolbox
```

签名归档及导出的 IPA 保存在 `build/<时间>/`，也可用第三个参数指定输出目录。导出的 IPA 可通过 Apple Configurator 等支持设备安装的工具安装到签名描述文件允许的设备。Xcode 中也可以为 App 和扩展选择开发团队并直接 Run 到设备。

真机验收可从室外精确定位、转动指南针、开启实际行程后锁屏、查看实时活动、信号中断恢复、结束行程及 CSV 导出这几项验证。实时活动可见位置由设备、系统设置及硬件决定。

## 参考

- [Google Play 原版功能说明](https://play.google.com/store/apps/details?id=com.eclipsim.gpsstatus2)
- [Apple iOS / iPadOS 27 SDK](https://developer.apple.com/documentation/ios-ipados-release-notes/ios-ipados-27-release-notes)
- [Apple Core Location](https://developer.apple.com/documentation/corelocation)
- [Apple ActivityKit](https://developer.apple.com/documentation/activitykit)

## GitHub Actions 云端构建

工程根目录的 `.github/workflows/ios.yml` 使用 GitHub 托管的 `xcode-27` 运行器。推送到 `main` 后，工作流会先编译真机目标，再运行 iPhone 和 iPad 模拟器测试。Xcode 日志与测试结果保存在运行页面的 `xcode-27-results` 工件中。也可在 Actions 页面手动运行。

如需在同一工作流导出到已注册设备使用的 Ad Hoc IPA，请在仓库的 Settings → Secrets and variables → Actions 中配置以下项目。用同一 Apple Distribution 证书创建主应用和实时活动扩展的两个 Ad Hoc 描述文件。两个描述文件都应包含目标设备。

| 类型 | 名称 | 内容 |
| --- | --- | --- |
| Variable | `IOS_TEAM_ID` | Apple Developer Team ID |
| Variable | `IOS_BUNDLE_ID` | 主应用 Bundle ID。扩展 ID 由它加上 `.LiveActivity` 得到 |
| Secret | `IOS_DISTRIBUTION_P12` | 含 Apple Distribution 私钥的 .p12 文件的 Base64 |
| Secret | `IOS_DISTRIBUTION_P12_PASSWORD` | .p12 导出密码 |
| Secret | `IOS_APP_PROFILE` | 主应用 Ad Hoc .mobileprovision 文件的 Base64 |
| Secret | `IOS_WIDGET_PROFILE` | 实时活动扩展 Ad Hoc .mobileprovision 文件的 Base64 |

在 Actions 的 `iOS 27` 工作流中选择 Run workflow，勾选 `Export a signed Ad Hoc IPA for registered devices`。编译和测试通过后，签名任务会生成并检查 IPA，可从该次运行的 `GPSToolbox-AdHoc` 工件下载。证书和描述文件应直接填入 GitHub Secrets。
