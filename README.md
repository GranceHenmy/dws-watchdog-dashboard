# DWS Watchdog Dashboard

一个面向 Windows 的本地 DWS 值守仪表盘。它使用 WinForms + Microsoft Edge WebView2 提供原生窗口、清晰的高 DPI 显示、独立任务栏图标和每 10 秒自动刷新的本地状态页面。

> 本仓库不包含 DWSWatchdog 主程序、钉钉账号配置、授权凭据、消息内容或运行日志。安装时，每位使用者必须选择自己合法获得的 `DWSWatchdog.exe`，并独立完成钉钉登录授权。

## 功能

- [新版值守中心](docs/值守中心.md) 支持切换趋势指标，并结合事件总线与消费者状态判断监听是否正常。

- 原生 Windows 窗口与多尺寸任务栏图标
- Per-Monitor V2 高 DPI 清晰显示
- 今日监控、待关注、TODO 与七日趋势
- 单聊、群聊、提及的脱敏统计
- 本地计划任务和登录状态展示
- 用户登录后自动启动值守
- 本地接口仅监听 `127.0.0.1:18761`

## 下载与安装

当前版本：v2.2.0

- [安装程序（推荐）](https://github.com/GranceHenmy/dws-watchdog-dashboard/releases/download/v2.2.0/DWS-Watchdog-Consumer-Setup-2.2.0.exe)
- [安装程序 SHA-256](https://github.com/GranceHenmy/dws-watchdog-dashboard/releases/download/v2.2.0/DWS-Watchdog-Consumer-Setup-2.2.0.sha256.txt)
- [完整压缩包](https://github.com/GranceHenmy/dws-watchdog-dashboard/releases/download/v2.2.0/DWS-Watchdog-Dashboard-2.2.0.zip)
- [压缩包 SHA-256](https://github.com/GranceHenmy/dws-watchdog-dashboard/releases/download/v2.2.0/DWS-Watchdog-Dashboard-2.2.0.sha256.txt)
- [发布说明](https://github.com/GranceHenmy/dws-watchdog-dashboard/releases/tag/v2.2.0)

安装步骤见 [docs/安装与使用.md](docs/安装与使用.md)。

## 从源码构建

系统要求：Windows 10/11、Windows PowerShell 5.1、.NET Framework 4.6.2 或更高版本。

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\build-native.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\build-installer.ps1
```

构建脚本会从 NuGet 获取官方 Microsoft WebView2 SDK，并从微软获取 Evergreen WebView2 Runtime 引导程序。构建产物写入 `artifacts`。

## 安全边界

- 不要把 `config.json`、日志、授权导出、令牌或个人版 `DWSWatchdog.exe` 提交到仓库。
- 安装器只复制使用者在本机主动选择的主程序。
- 仪表盘 API 只返回汇总统计，不返回消息正文、发送者或会话标识。
- 当前发布包未进行作者代码签名，Windows 可能显示未知发布者提醒。

详细说明见 [SECURITY.md](SECURITY.md)。

---

## 原创与引用说明

本仓库中由作者独立完成的原创内容，引用或转载时须注明本仓库来源；第三方库、模型、数据集、角色及素材的权利归原权利人所有，并遵循各自许可。谢谢。
