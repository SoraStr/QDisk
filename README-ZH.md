# QDisk

> macOS 磁盘健康监视器 — 通过原生 IOKit 插件接口读取 NVMe 和 ATA 驱动器的 SMART 属性。

**QDisk** 提供了一个简洁的原生 macOS 界面，用于查看存储设备的 S.M.A.R.T.（自监测、分析与报告技术）数据。它采用与 smartmontools 相同的方式——苹果官方的 `IOATASMARTInterface` / `IONVMeSMARTInterface` COM 插件接口——来获取完整的 NVMe SMART/健康信息日志和 ATA SMART 属性表，无需使用逆向工程的 IOConnect 调用。

## 功能特性

- **原生 IOKit SMART 访问** — 使用 `IOCreatePlugInInterfaceForService` + COM 虚函数表调用，与 smartmontools 实现一致
- **NVMe & ATA 双支持** — 读取完整的 NVMe SMART/健康日志（14 个字段）和 ATA 属性表（30 个属性及阈值）
- **无需 root 权限** — macOS 上 NVMe SMART 数据无需 `sudo` 即可访问
- **树形磁盘列表** — 层级显示：整盘为父节点，分区为子节点
- **方向感知健康评估** — 正确处理"值越低越好"的属性（温度、错误计数）和"值越高越好"的属性（备用空间、剩余寿命）
- **UInt32 归一化值** — 计数器不再受 255 上限限制，显示完整数值并带千位分隔符
- **四语言国际化** — English、简体中文、繁體中文、日本語，根据系统语言自动切换
- **诊断工具** — `SMARTDiag` 命令行工具，用于测试和调试 SMART 读取管线

## 界面预览

```
┌─ 磁盘列表 ────────────────┐  ┌─ 详细信息 ───────────────────────────────┐
│ ▼ disk0                  │  │  disk0                                      │
│   APPLE SSD AP0512Z      │  │  APPLE SSD AP0512Z                          │
│   500.3 GB  ✅ 已验证     │  │  ┌──────────┐  型号: APPLE SSD AP0512Z     │
│   ├─ disk0s1  209.7 MB   │  │  │  已验证  │  序列号: 05a1708611d9a02e    │
│   ├─ disk0s2  494.3 GB   │  │  │   ●───   │  容量: 500.3 GB              │
│   └─ disk0s3  5.4 GB     │  │  └──────────┘  协议: NVMe                  │
│                           │  │               温度: 41°C                   │
│ ▼ disk8                  │  │                                            │
│   HP SSD EX900 1TB       │  │  SMART 属性                                │
│   1 TB        ✅ 已验证   │  │  ┌──────────────────────────────────────┐  │
│                           │  │  │ ID  名称                当前  阈值   │  │
│                           │  │  │ 200 严重警告              100    1 ✅│  │
│                           │  │  │ 201 温度                   41   70 ✅│  │
│                           │  │  │ 202 可用备用空间           100   99 ⚠│  │
│                           │  │  │ 204 已用寿命百分比         100   10 ✅│  │
│                           │  │  │ 205 读取数据单元     6,357,771   0  —│  │
│                           │  │  │ 210 通电次数              102    0  —│  │
│                           │  │  │ 211 通电时间               40    0  —│  │
│                           │  │  │ 212 非正常关机次数           4    1 ❌│  │
│                           │  │  └──────────────────────────────────────┘  │
└───────────────────────────┘  └────────────────────────────────────────────┘
```

## 系统要求

- macOS 14.0 (Sonoma) 或更高版本
- Swift 5.9+
- Apple Silicon 或 Intel Mac

## 快速开始

```bash
# 克隆仓库
git clone git@github.com:soranosoranosora/QDisk.git
cd QDisk

# 构建并运行
make build
make run
```

构建产物：
- `QDisk.app` — 带图标的 macOS 应用包
- `./QDiskApp` — 独立可执行文件
- `SMARTDiag` — 命令行诊断工具（`swift run SMARTDiag`）

## 获取的 SMART 数据

### NVMe（日志页 0x02）

| 字段 | 说明 |
|------|------|
| 严重警告 | 位掩码：备用不足、温度警告、已降级、只读、备份失败 |
| 综合温度 | 开尔文 → 摄氏度 |
| 可用备用空间 | 剩余百分比 |
| 已用寿命百分比 | 0 = 全新，100 = 寿命耗尽 |
| 读取/写入数据单元 | 512 字节单元数（×1000 为字节数） |
| 主机读取/写入命令 | 已执行的命令总数 |
| 控制器繁忙时间 | 分钟 |
| 通电次数 / 通电时间 | 生命周期计数器 |
| 非正常关机次数 | 意外断电次数 |
| 介质错误 / 错误日志条目 | 数据完整性错误计数 |

### ATA（SMART READ DATA）

30 个属性，包含归一化的当前值/最差值/阈值和原始厂商数据。

## 架构

```
Sources/
├── SMARTCore/              # 核心库（无 UI 依赖）
│   ├── SMARTInterface.swift # IOKit COM 插件虚函数表封装
│   ├── SMARTService.swift   # 设备发现和 SMART 读取管线
│   ├── ATACommand.swift     # ATA SMART / IDENTIFY 解析
│   ├── NVMeCommand.swift    # NVMe SMART 日志解析
│   ├── L10n.swift           # 本地化引擎（en/zh-Hans/zh-Hant/ja）
│   └── Models/              # DiskInfo、SMARTAttribute、SMARTStatus
├── QDiskApp/               # SwiftUI 图形界面
│   ├── Views/               # ContentView、DiskListView、DiskDetailView 等
│   └── ViewModel/           # SMARTViewModel + DiskTreeNode
└── SMARTDiag/              # 命令行诊断工具
```

### SMART 读取管线

```
IOBSDNameMatching
  → 遍历 IORegistry 父节点链 → 寻找支持 SMART 的节点
    → IOCreatePlugInInterfaceForService（ATA 或 NVMe UUID）
      → COM QueryInterface → SMART 接口虚函数表
        → SMARTReadData / GetLogPage / GetIdentifyData
          → 解析原始字节 → SMARTAttribute 数组
```

## 开源协议

MIT License — 详见 [LICENSE](LICENSE) 文件。

---

[English Documentation](README.md)
