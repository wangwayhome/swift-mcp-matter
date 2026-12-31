# Matter Desk 桌面效果图

[English](screenshots.md) · [日本語](screenshots.ja.md) · **简体中文**

[返回中文首页](../README.zh-CN.md) · [快速上手](quick-start.md) · [真机验收记录](hardware-verification.md)

以下截图展示 Matter Desk 1.3.0 的简体中文界面。首次启动时，请在侧栏底部的 **Language** 中选择 **简体中文**。设备、房间、读数和测试结果均为演示数据。

[设备总览](#设备总览) · [灯光控制](#灯光控制) · [订阅回放](#订阅回放) · [归档中心](#归档中心) · [验收中心](#验收中心)

## 设备总览

按房间和 MCP 权限筛选设备。每张卡片显示当前状态、连接方式和控制器名额。点击顶部订阅数可查看每台设备的记录。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="screenshots/zh-CN/overview-dark.png">
  <img src="screenshots/zh-CN/overview.png" alt="Matter Desk 的九台演示设备，包括灯、传感器、插座、网关、开关、窗帘和风扇">
</picture>

[浅色](screenshots/zh-CN/overview.png) · [深色](screenshots/zh-CN/overview-dark.png)

## 灯光控制

选择灯具后，可查看亮度和色温范围。拖动滑杆只会调整待发送的值，点击「应用」才会下发。开关按钮可直接切换灯光。也可以[通过 Codex 控制灯光](../README.zh-CN.md#用自然语言开关灯)。

![灯具端点的开关、亮度、色温和 Thread 网络信息](screenshots/zh-CN/light.png)

## 订阅回放

选中传感器后，顶部继续更新报告数和保留条数，底部曲线停在选中的时刻。用「开始归档」保留之后的变化。详见[连续归档](archives.md)和 [HA 历史对照](replay.md)。

![温湿度传感器的订阅计数、连续归档入口和半小时温度曲线](screenshots/zh-CN/replay.png)

## 归档中心

勾选设备后，查看首轮能保存的条数和预计卷数。选择每卷条数和时长，开始后可以单独停止一台。通过「打开目录」查看分卷和导出多设备活动报告。详见[归档使用说明](archives.md)。

![归档中心显示所选设备、已覆盖的记录数、首轮记录量、归档时长和每卷条数](screenshots/zh-CN/archives.png)

## 验收中心

选择设备、轮次和采样间隔。点击报告中的设备行，查看每轮的读取耗时以及 P50、P95 和最大值。详见[验收中心说明](lab.md)。

![验收中心的只读稳定性测试、逐台统计和分轮耗时柱状图](screenshots/zh-CN/stability.png)
