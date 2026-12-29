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

> [!IMPORTANT]
> **0.2.3 改进了后台电源服务的授权引导.** 如果 macOS 拦截服务启动, 请按窗口提示检查对应的系统设置. 保持窗口打开, 授权后 WakeBar 会自动重连. 也可以点 `稍后`, 继续在每次修改电源设置时授权.

1. 在 [Releases](https://github.com/iliucoco/WakeBar/releases/latest) 下载 `WakeBar-*-macOS-universal.dmg`. 支持 macOS 14 及以上版本, 适用于 Apple Silicon 和 Intel Mac.
2. 校验并打开 DMG. 退出旧版, 将左侧的 `WakeBar.app` 拖到右侧的 `Applications` 文件夹, 弹出磁盘映像, 从应用程序打开 WakeBar. 此包使用 ad hoc 临时签名, 没有个人 Apple 开发者签名, 未经 Apple 公证. 首次打开如遇系统拦截, 请查看发布页说明.
3. 打开 WakeBar, 点击菜单栏的太阳图标. 绿色圆点标出当前供电方式. 点击面板外部即可收起.

## 常用功能

| 想做什么 | 操作 |
| --- | --- |
| 接电保持常亮, 拔电自动节能 | 选择 `快捷方案` 中的 `接电常亮, 电池节能`. 电池下空闲 5 分钟息屏, 15 分钟睡眠. |
| 只在演示时保持亮屏 | 在 `临时常亮` 选择时长. 到期或退出后自动结束, 原有设置不变. |
| 分别设置两种供电方式的屏保 | 在 `自动屏保` 行选择时间或关闭. 保持 WakeBar 运行, 插拔电源时会自动切换. |
| 排查 Mac 为什么不睡眠 | 打开 `阻止睡眠的进程`, 按进程名和 PID 查看每条请求的类型、原因、开始时间、持续时长和超时设置. 仅显示系统提供的信息. 将指针移到原因上可查看原文. |
| 更新 WakeBar | 点击 `检查更新` 查看最新正式版和更新日志. 可选择 `稍后再说` 或 `下载更新`. 下载并通过 SHA-256 校验后, 访达会显示 ZIP. 退出 WakeBar, 解压并替换应用程序文件夹中的旧版. |

面板随电源、电量、偏好设置和睡眠请求的变化自动更新. 也可点击右上角的刷新按钮手动核对. 地球图标可切换简体中文、英语和日语, 默认跟随系统. 应用名称始终显示为 `WakeBar`.

自动恢复需要已启用的后台电源服务. 在 WakeBar 中开启 `全局禁眠`, 或启动 WakeBar 时全局禁眠已经开启, 自动恢复就会生效. 即使面板已关闭, 如果其他应用关闭禁眠, WakeBar 也会尝试重新开启. 如果 30 秒内再次冲突, WakeBar 会停止恢复并提示你检查其他应用. 在 WakeBar 中关闭全局禁眠或退出应用即可停止自动恢复. 退出应用会保留系统设置.

> [!WARNING]
> 开启全局禁眠后, Mac 合盖仍可能运行、发热和耗电. 放入包中前请在 WakeBar 中关闭全局禁眠, 并确认 Mac 已睡眠或关机.

## Agent 伪锁屏

打开菜单栏面板, 选择 `Agent 伪锁屏`. 如果显示 `设置键鼠权限`, 点击 `打开系统设置`. 若列表中没有 WakeBar, 点 `+` 从应用程序中添加 WakeBar.app.

在 macOS 27.3 上, 权限页名为 `系统与App保护覆盖`. 全局键鼠过滤需要 `控制整台Mac和所有App` 权限. 此权限范围较广, 请确认信任 WakeBar 后再开启. 较早版本按面板提示打开对应开关. 重新打开 WakeBar 面板或点击右上角刷新, 权限通过后再选择模式.

| 模式 | 适用场景 |
| --- | --- |
| 显示锁屏页 | 适合 Codex 等按窗口操作的工具. 每块屏幕显示 WakeBar 时钟, 不抢占目标窗口的输入焦点. 整屏截图中会出现锁屏页. |
| 黑屏模式 | 适合 Skydive 等依赖整屏画面的工具. 临时将显示器的 RGB 输出调为黑色, 保留桌面画面供软件捕获. 镜像或不支持调色的显示器无法使用此模式. 离开前请确认所有屏幕都已变黑. |

在本机按键或点击鼠标会显示锁屏页并调出 macOS 身份验证. 使用 Touch ID 或 Mac 登录密码返回桌面. 取消验证会恢复遮挡. 显示配置变化或黑屏失效时, WakeBar 会尝试切换到锁屏页. 会话独立保持唤醒, 不改动临时常亮计时、屏保、合盖或系统锁定策略. 系统实际锁定后, GUI 操作仍可能暂停.

> [!WARNING]
> 伪锁屏用于防旁观和误触. Mac 仍处于解锁状态. WakeBar 按事件来源过滤常见物理键鼠输入, 软件输入仍可操作桌面. 系统快捷键、触控板手势、虚拟输入设备和安全输入可能不受过滤. 退出或强制结束 WakeBar 会解除遮挡. 需要访问保护时请用 macOS 锁屏 (`Control + Command + Q`).

## 更新来源

每次点击 `检查更新` 都会请求 GitHub Releases. 系统地区为中国大陆时默认优先使用 [jsDelivr CDN](https://cdn.jsdelivr.net), 可在更新面板切换来源. GitHub 超时或无法连接时, WakeBar 会核对 CDN 清单中版本文件名和 SHA-256 的发布者签名, 并提示缓存可能有延迟. 签名缺失或无效时不会提供该更新. 下载失败或校验不通过时会自动尝试另一来源. 取消下载会停止重试. WakeBar 不会自动安装更新.

## 登录项与权限

从 `/Applications/WakeBar.app` 首次运行时, 点 **安装服务** 并完成 macOS 管理员验证. 也可随时从菜单栏的 **后台电源服务** 进入. 等状态显示 **已启用** 后, 当前登录的管理员可直接修改自动息屏, 空闲睡眠和全局禁眠. 若显示 **待批准**, 请打开登录项允许后台活动, 再返回 WakeBar.

若 macOS 提示无法验证 `local.coco.WakeBar.PowerService.Installed`, 在引导中点 **打开隐私与安全**, 到主页面下方的 **安全性** 查看. 仅在信任下载来源并核对服务名后, 点 **仍要打开** 并按系统提示确认. 若提示恶意软件或文件损坏, 请停止安装. 电源服务无需授予控制整台 Mac 的权限.

保持引导窗口打开, WakeBar 每 5 秒检查一次连接, 最多 2 分钟. 授权后返回窗口会立即检查, 也可以点 **重新检查**. 自动检查不会重新安装服务或重放电源修改.

macOS 按需以 root 权限启动服务, 仅处理受限的电源请求. 服务和应用相互核对程序签名摘要. 升级后如显示 **待更新**, 请在此重新安装. 删除应用前, 请先点 **卸载服务**. 跳过或卸载后, 手动修改电源设置仍可逐次授权, 全局禁眠不会自动恢复. WakeBar 不接收或保存管理员密码.

以下电源服务授权步骤仅适用于带 Apple Team ID 的构建. 伪锁屏的键鼠权限请按上方引导单独设置.

1. 如需修改自动息屏、空闲睡眠或全局禁眠, 点击面板底部的 **打开登录项**.
2. 向下找到 **后台 App 活动**, 打开 **WakeBar.app** 右侧的开关. 部分 macOS 版本将此区域称为 **App 后台活动** 或 **允许在后台**. 首次批准可能需要管理员验证.
3. 重新打开菜单栏面板. 授权成功后, 提示消失, 电源设置可以编辑.

**登录时自动启动** 只决定登录后是否自动打开应用, 可按需开启. 未授权后台运行时, 仍可查看状态、调整屏保和使用临时常亮.

## 从源码构建

安装支持 Swift 6 的 Xcode 后, 在项目目录执行以下命令即可构建预览版.

```sh
swift test
CODE_SIGN_IDENTITY=- ./build.zsh
```

如已安装 Apple Development 证书, 直接运行 `./build.zsh` 即可构建签名预览版. 两种方式都会在 `dist/` 中生成 `WakeBar-<版本号>-macOS-universal-preview.zip` 和同名的 `.zip.sha256` 校验文件. 解压 ZIP 后即可使用.

另需生成拖动安装 DMG 时, 在 Python 3.11 以上的虚拟环境中安装下方依赖, 再执行打包命令.

```sh
python -m pip install --only-binary=:all: --require-hashes -r Tools/dmg-requirements.txt
CODE_SIGN_IDENTITY=- ./build.zsh --dmg
```

预览版和正式版都在临时目录中构建 `WakeBar.app`, 打包成功后自动清理临时目录. 可用 `DIST_DIR` 指定输出目录.

公开发布使用版本标签对应的 GitHub Actions DMG 和 ZIP. 去掉文件名中的 `-preview`, 保持文件内容不变. 为 DMG 提供独立的 `.dmg.sha256` 文件. `SHA256SUMS` 只包含 ZIP 一行, 用 `Tools/SignUpdate.swift` 生成 `SHA256SUMS.sig`, 保持现有更新客户端兼容. 请妥善备份钥匙串中的 `local.coco.WakeBar.UpdateSigning` 项. 更换密钥前需先为已安装的客户端安排公钥迁移.

[MIT 许可证](LICENSE) · Copyright (c) 2026 iliucoco
