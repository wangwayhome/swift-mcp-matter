# Matter Desk 桌面效果图

[返回首页 / README](../README.md) · [快速上手](quick-start.md) · [真机验收记录](hardware-verification.md)

以下截图由 Matter Desk 1.3.0 的 macOS 原生界面渲染。设备、房间、读数和测试结果均为演示数据。

These screenshots show the native macOS interface with sample devices, readings and test results. See [hardware verification](hardware-verification.md) for real device checks.

## 设备总览 · Device overview

按房间和 MCP 权限筛选设备。每张卡片显示当前状态、连接方式和控制器名额。点击顶部订阅数可查看每台设备的记录。

Filter by room and MCP access. Open a card for device details or select the subscription count to review recent records.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="screenshots/overview-dark.png">
  <img src="screenshots/overview.png" alt="Matter Desk 的九台演示设备，包括灯、传感器、插座、网关、开关、窗帘和风扇">
</picture>

[浅色 / Light](screenshots/overview.png) · [深色 / Dark](screenshots/overview-dark.png)

## 灯光控制 · Light controls

选择灯具后，可查看亮度和色温范围。拖动滑杆只会调整待发送的值，点击「应用」才会下发。开关按钮可直接切换灯光。

The sliders stage brightness and color temperature until you select Apply. The power button switches the light immediately.

![灯具端点的开关、亮度、色温和 Thread 网络信息](screenshots/light.png)

## 订阅回放 · Subscription replay

选中传感器后，顶部继续更新报告数和保留条数，底部曲线停在选中的时刻。用「开始归档」保留之后的变化。详见[连续归档](archives.md)和 [HA 历史对照](replay.md)。

The counters update while the chart stays fixed. Start a recording to keep future changes or compare a snapshot with Home Assistant History.

![温湿度传感器的订阅计数、连续归档入口和半小时温度曲线](screenshots/replay.png)

## 归档中心 · Multi-device recording

勾选设备后，查看首轮能保存的条数和预计卷数。选择每卷条数和时长，开始后可以单独停止一台。通过「打开目录」查看分卷和导出多设备活动报告。详见[归档使用说明](archives.md)。

Select devices to preview how many records and files will be saved initially. Choose a duration and part size, then stop individual devices as needed. Open a recording directory to review all its parts or export a shared timeline.

![归档中心显示所选设备、已覆盖的记录数、首轮记录量、归档时长和每卷条数](screenshots/archives.png)

## 验收中心 · Stability tests

选择设备、轮次和采样间隔。点击报告中的设备行，查看每轮的读取耗时以及 P50、P95 和最大值。详见[验收中心说明](lab.md)。

Choose devices, rounds and a sampling interval. Select a row to inspect read times for each round and compare the median, P95 and maximum.

![验收中心的只读稳定性测试、逐台统计和分轮耗时柱状图](screenshots/stability.png)
