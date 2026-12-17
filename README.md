<p align="center">
  <img src=".github/assets/wakebar.png" width="108" height="108" alt="WakeBar">
</p>
<h1 align="center">WakeBar</h1>
<p align="center">在 Mac 菜单栏查看电源状态, 分别设置电池和接电时的息屏、睡眠与屏保时间.</p>
<p align="center">
  <strong>简体中文</strong> · <a href="README.en.md">English</a> · <a href="README.ja.md">日本語</a>
</p>
<p align="center">
  <a href="https://github.com/iliucoco/WakeBar/releases/latest"><strong>下载最新版</strong></a> ·
  <a href="https://github.com/iliucoco/WakeBar/releases">更新日志</a> ·
  <a href="https://github.com/iliucoco/WakeBar/issues">反馈问题</a>
</p>
<p align="center">
  <a href="https://github.com/iliucoco/WakeBar/actions/workflows/build.yml"><img src="https://github.com/iliucoco/WakeBar/actions/workflows/build.yml/badge.svg?branch=main" alt="Build WakeBar"></a>
</p>

## 快速开始

1. 在 [Releases](https://github.com/iliucoco/WakeBar/releases/latest) 下载 `WakeBar-*-macOS-universal.zip`. 支持 macOS 14 及以上版本, 适用于 Apple Silicon 和 Intel Mac.
2. 按发布页说明校验并解压, 将 `WakeBar.app` 拖到应用程序文件夹. 当前版本使用 Apple Development 签名, 未经 Apple 公证. 如遇系统拦截, 请查看发布页的首次打开说明.
3. 打开 WakeBar (醒屏), 点击菜单栏的太阳图标. 绿色圆点标出当前供电方式. 选中设置后立即生效, 点击面板外部即可收起.

## 常用功能

| 想做什么 | 操作 |
| --- | --- |
| 接电保持常亮, 拔电自动节能 | 选择 `快捷方案` 中的 `接电常亮, 电池节能`. 电池下空闲 5 分钟息屏, 15 分钟睡眠. |
| 只在演示时保持亮屏 | 在 `临时常亮` 选择时长. 到期或退出后自动结束, 原有设置不变. |
| 分别设置两种供电方式的屏保 | 在 `自动屏保` 行选择时间或关闭. 保持 WakeBar 运行, 插拔电源时会自动切换. |
| 排查 Mac 为什么不睡眠 | 打开 `阻止睡眠的进程`, 查看进程名、PID 和阻止的睡眠类型. |

面板随电源、电量、偏好设置和睡眠请求的变化自动更新. 右上角显示上次更新时间, 可点击刷新按钮手动核对. 地球图标可切换简体中文、英语和日语, 默认跟随系统.

> [!WARNING]
> 开启全局禁眠后, Mac 合盖仍可能运行、发热和耗电. 退出 WakeBar 不会撤销此设置. 放入包中前请关闭全局禁眠, 并确认 Mac 已睡眠或关机.

## 登录项与权限

在系统设置的 `通用 > 登录项与扩展` 中, 两个选项可以独立管理.

- **登录时自动启动** 决定登录后是否自动显示菜单栏图标, 可按需开启.
- **允许在后台运行** 让电源服务修改自动息屏、空闲睡眠和全局禁眠. 首次批准可能需要管理员验证. 未批准时仍可查看状态、调整屏保和使用临时常亮.

[Actions 预览版](https://github.com/iliucoco/WakeBar/actions/workflows/build.yml) 不注册电源服务. 如需修改系统电源设置, 请使用 Releases 中的签名版.

## 从源码构建

安装支持 Swift 6 的 Xcode 后, 在项目目录执行以下命令即可构建预览版.

```sh
swift test
CODE_SIGN_IDENTITY=- ./build.zsh
```

如已安装 Apple Development 证书, 直接运行 `./build.zsh` 即可构建签名版. 输出文件为 `dist/WakeBar.app`.

[MIT 许可证](LICENSE) · Copyright (c) 2026 iliucoco
