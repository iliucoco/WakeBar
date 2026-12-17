# WakeBar

WakeBar (醒屏) 是 macOS 菜单栏上的电源与屏保工具. 它只在本机运行, 支持英文和简体中文.

## 下载

从 [GitHub Releases](https://github.com/iliucoco/WakeBar/releases/latest) 下载名称以 `macOS-universal.zip` 结尾的应用包, 支持 macOS 14 及以上的 Apple Silicon 和 Intel Mac. 安装前请阅读发布页中的签名、首次启动和合盖使用提示. 仓库为私有时需要先登录有访问权限的 GitHub 账号.

[GitHub Actions](https://github.com/iliucoco/WakeBar/actions/workflows/build.yml) 在推送到 main、推送版本标签或手动运行时自动构建预览版. 在成功运行的 Artifacts 区域可下载 `preview.zip` 结尾的压缩包. 它使用临时签名, 可以查看电源配置、管理屏保和临时常亮, 不会注册特权服务. 如需修改永久电源设置, 请使用签名发布版.

## 首次使用

1. 把 `WakeBar.app` 放入「应用程序」并打开. 点击菜单栏的太阳图标展开面板, 切换到其他窗口时面板自动收起.
2. 应用启动时会向 macOS 注册电源服务. 如果出现「打开登录项」, 在「系统设置 > 通用 > 登录项与扩展」允许 WakeBar 在后台运行. 首次批准可能需要管理员验证. 在获得批准前, 可以查看设置、修改屏保和使用临时常亮.
3. 在面板中打开「登录时自动启动」, 即可在登录 macOS 后自动运行. 该选项与电源服务授权分开管理. 点击顶部的地球图标可以选择跟随系统、English 或简体中文, 默认跟随系统.

## 使用

- 面板展开时每 3 秒刷新, 绿色圆点标出当前电源. 选择时间、切换开关或选择快捷方案后立即写入并读回核对. 如果只改一个时间, 其他时间保持不变.
- 电池和接电可分别设置自动息屏、空闲睡眠与自动屏保. 在另一列调整屏保只保存该列的时间, 切换供电时才应用. macOS 只有一个当前屏保时间, 因此 WakeBar 需要保持运行才能自动切换. 面板收起后继续监听插拔电源和唤醒通知. 退出应用时保留最后生效的时间.
- 开启「全局禁眠」会立即修改两种供电状态下的 `SleepDisabled`. 合盖后电脑仍可能运行和发热, 放入包中前请关闭. 关闭后实际合盖行为由 macOS 和外接设备决定.
- 「临时常亮」阻止自动息屏和空闲睡眠, 到期、手动结束或退出后释放, 不修改屏保、锁屏或合盖设置.
- 「阻止睡眠的进程」显示当前相关的进程名、PID 和睡眠类型. 按 Control + Command + Q 可手动锁屏.

## 快捷方案

| 方案 | 电池息屏 / 睡眠 | 接电息屏 / 睡眠 | 自动屏保 | 全局禁眠 |
| --- | --- | --- | --- | --- |
| 接电常亮, 电池节能 | 5 分钟 / 15 分钟 | 永不 / 永不 | 关闭 | 关闭 |
| 开盖常亮 | 永不 / 永不 | 永不 / 永不 | 关闭 | 关闭 |
| 持续运行, 全局禁眠 | 永不 / 永不 | 永不 / 永不 | 关闭 | 开启 |

选择方案后, 两列屏保时间都会设为关闭. 全局禁眠和其他进程的电源请求可能影响实际睡眠行为.

## 权限与核对

主程序通过系统的 SMAppService 注册按需启动的电源服务. 主程序和服务通过 XPC 检查对方的签名团队及标识符. 服务仅接受当前登录管理员通过本应用提交的有限时间值和全局禁眠开关, 不接受任意命令, 不保存密码. 获批后修改电源设置无需逐次授权. 如需撤回权限, 请在系统登录项中关闭相应后台服务.

屏保时间以秒为单位, 存储在当前用户、当前主机的 `com.apple.screensaver` 偏好域中. 已写入的设置在退出应用后仍然保留. 应用不更改密码策略和休眠模式. 写入前会重新读取系统值. 如果写入中途失败, 已生效的选项会保留, 面板刷新并显示错误.

可以在终端只读核对当前值.

```sh
pmset -g custom
pmset -g
pmset -g batt
pmset -g assertions
defaults -currentHost read com.apple.screensaver idleTime
```

## 本地开发

需要 macOS 14 或更新版本及支持 Swift 6 的 Xcode. 完整构建默认使用本机的 Apple Development 身份, 可通过 `CODE_SIGN_IDENTITY` 指定 Developer ID Application 身份. 没有证书时可用 `CODE_SIGN_IDENTITY=- ./build.zsh` 构建预览版. 应用没有第三方依赖. 开发构建未公证.

```sh
swift test
./build.zsh
open dist
```

安装前请先退出运行中的旧版. 测试使用模拟电源写入和独立屏保测试域, 并在本机创建 2 秒的常亮请求以验证到期释放.

## 发布

版本标签使用 `V<版本号>`, 与 `Info.plist` 的 `CFBundleShortVersionString` 保持一致. 在本机用签名身份构建后运行下列命令, 将输出的 ZIP 和 `SHA256SUMS` 一起上传至同一 GitHub Release. 发布后工作流会自动下载并验证压缩包、签名、双架构和许可证, 再将签名版 ZIP 保存为构建产物. 构建产物保留 30 天, Release 附件单独保留.

```sh
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
cd dist
ditto -c -k --keepParent WakeBar.app "WakeBar-$version-macOS-universal.zip"
shasum -a 256 "WakeBar-$version-macOS-universal.zip" > SHA256SUMS
```

## 许可证

[MIT License](LICENSE) · Copyright (c) 2026 iliucoco
