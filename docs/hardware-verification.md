# Matter Desk 0.5.0 验收记录

环境为 Apple Silicon、macOS 27.3、Swift 6.4.4。表中仅列测试范围和汇总结果。现场配置、原始诊断和逐设备报告保留在本地。

## 验收结果

| 项目 | 结果与范围 |
| --- | --- |
| 独立 MCP 进程 | 重载本机配对存储，5 台设备可达，28 项只读检查通过 |
| 桌面端共享控制器 | 同一组设备 28 项只读检查通过，端点、集群、控制器计数与独立进程一致 |
| 设备能力 | 含根端点共 12 个端点、86 个服务端集群、890 个属性和 212 条设备声明可接受的命令。未逐条调用命令 |
| 多端点开关 | 省略端点时提示歧义，明确端点能正确解析，错误端点被拒绝。`preview_target` 均返回 `sent=false` |
| 温湿度订阅 | 先收到初始值，随后观察到自然变化。某一客户端停止监听后，其余客户端能继续读取 |
| 并发与退出 | 一个长连接订阅期间加入 9 个短会话，其中 3 个直接中断。原订阅继续收到报告，未丢失游标。第二个桌面实例无法取得存储锁 |
| 控制器总览 | 按厂商分组核对，识别本机，筛选已满设备后仍可以导出全部 5 行。桌面摘要与 MCP 统计一致 |
| Thread 色温灯 | 开发版完成关灯、开灯、亮度和色温控制与恢复，8 项检查通过。恢复后再次读取一致，HA 也记录了开关变化 |
| HA 离线诊断 | 桌面端和 CLI 的双路设备摘要一致。`live=false`，没有为离线检查增加控制器或切换实际负载 |
| 发布包 | 通过 SHA-256 校验和本机签名检查，解压后的 CLI 可运行。验证了 24 个 MCP 工具的定义，未做 Apple 公证 |
| 自动化测试 | 调试与发布配置各通过 48 项 Swift Testing 测试 |

测试样本中有一台实验传感器使用了桌面端的一次性认证例外，记录为 `unverified_test_device`，保持只读。其他 4 台通过严格认证。新增配对默认只读。

## 复验步骤

在隔离的实验环境中使用已有配对记录，或按照[快速上手](quick-start.md)通过 HA 共享设备。运行独立进程检查前退出 Matter Desk 和已占用控制器的客户端。每次选择新的报告文件名。

~~~bash
swift test --disable-automatic-resolution
swift test -c release --disable-automatic-resolution
Scripts/build-app.sh release
python3 Scripts/verify.py
python3 Scripts/verify.py --live --controllers --report .build/solo-check.json
open ".build/release/Matter Desk.app"
~~~

桌面应用显示「本机 MCP 已就绪」后执行以下命令。

~~~bash
python3 Scripts/verify.py --multi --controllers --report .build/desk-check.json
~~~

`--live` 调用只读工具核对设备、端点、能力和属性。`--controllers` 另查厂商分组与已占用的名额。`--multi` 检查并发订阅和会话隔离。报告中的序号按本次清单生成，不跨配对记录或控制器唯一。原始报告、临时配对码、凭据和 HA 导出文件应留在本机。

## 验证边界

- 直接授权的数量无法证明哪些平台正在控制设备。同名 Test 可能来自不同平台。现场观察到 HA 诊断缓存与实时授权数量不一致，配对前需要在原平台核对。不能仅凭厂商名或排序删除授权。
- 控制器从 [CSA 生产 DCL](https://on.dcl.csa-iot.org/dcl/pki/root-certificates) 同步公开证书，写入应用私有目录，未修改系统信任设置。参考 [Matter 证书同步脚本](https://github.com/project-chip/connectedhomeip/blob/master/credentials/fetch_paa_certs_from_dcl.py)。
- `run_light_test` 会实际改变灯光，需单独确认。命令回执、回读匹配和恢复成功分别记录。遇到超时先回读，切勿盲目重发。恢复仅反映最后一次回读，其他平台仍可随后改变设备。
- 灯光实控后增加的并发保护覆盖了步骤间变化、命令回读期间变化和回执丢失等情况。使用模拟驱动检验冲突、取消和恢复失败。发布版采用只读真机复验。
- 窗帘、风机、温控器和彩色灯未做真机验收。未对实际供电负载执行开关测试。
