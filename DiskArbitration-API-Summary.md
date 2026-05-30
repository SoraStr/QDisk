# Disk Arbitration 框架文档总结

> **来源**: [Apple Developer Documentation - Disk Arbitration](https://developer.apple.com/documentation/diskarbitration)
>
> **平台**: macOS 10.4+ / Mac Catalyst 13.0+
>
> **语言**: Swift（部分 API 仅提供 C/Objective-C 接口）

---

## 一、概述

**Disk Arbitration** 是 macOS 系统框架（`DiskArbitration.framework`），提供磁盘和卷管理的底层访问能力。它通过 **Disk Arbitration 守护进程（`diskarbitrationd`）** 协调多个客户端之间的磁盘操作，防止冲突。

### 主要功能

- **发现与监控**：检测磁盘、卷、存储设备的出现和消失
- **挂载与卸载**：以编程方式挂载（mount）和卸载（unmount）卷
- **磁盘声明（Claim）**：声明对磁盘的独占访问权（如格式化、分区工具所需）
- **弹出媒体**：弹出可移动媒体
- **重命名卷**：重命名已挂载的卷
- **通知机制**：接收磁盘状态变更的实时通知
- **审批拦截**：在挂载/卸载/弹出操作发生前进行审批（批准或拒绝）

---

## 二、核心概念

### 三大核心类型

| 类型 | 说明 |
|------|------|
| **`DASession`** | 会话对象，用于接收磁盘仲裁事件（通知、回调） |
| **`DADisk`** | 表示一个磁盘设备或卷的不透明对象 |
| **`DADissenter`** | 拒绝（dissent）对象，当需要拒绝某个磁盘操作时返回此对象，包含状态码和原因描述 |

### 关键设计模式

1. **会话-回调模式**：通过 `DASession` 注册回调，在 RunLoop 或 DispatchQueue 上接收事件
2. **匹配字典过滤**：注册回调时可通过 `CFDictionary` 指定匹配条件，过滤特定磁盘
3. **审批机制**：在挂载/卸载/弹出前，框架会调用审批回调，回调可返回 `nil`（批准）或 `DADissenter`（拒绝）
4. **声明（Claim）机制**：声明后独占磁盘访问权，阻止其他客户端挂载/弹出该磁盘
5. **异步操作**：挂载、卸载、弹出、重命名等均为异步操作，通过回调通知完成

---

## 三、模块结构

Disk Arbitration 框架在 Swift 中组织为以下模块：

| 模块 | 说明 |
|------|------|
| **DADisk.h** | 磁盘对象的创建与属性访问 |
| **DASession.h** | 会话创建与 RunLoop/DispatchQueue 调度 |
| **DADissenter.h** | 拒绝对象的创建与状态查询 |
| **DiskArbitration.h** | 核心操作和回调注册（挂载、卸载、弹出、声明等） |
| **DiskArbitration Constants** | 磁盘描述属性键常量（38个） |
| **DiskArbitration Data Types** | 选项类型别名（7个） |
| **DiskArbitration Enumerations** | 匿名枚举（选项常量值） |
| **DiskArbitration Functions** | 仅 C 的审批会话函数（4个） |

---

## 四、会话管理（DASession.h）

`DASession` 是所有 Disk Arbitration 交互的入口。必须先创建会话并调度到 RunLoop 或 DispatchQueue，才能接收回调。

### 函数列表

```swift
// 创建新会话
func DASessionCreate(_ allocator: CFAllocator?) -> DASession?

// 返回 DASession 的 Core Foundation 类型 ID
func DASessionGetTypeID() -> CFTypeID

// 在 RunLoop 上调度会话以接收回调
func DASessionScheduleWithRunLoop(
    _ session: DASession,
    _ runLoop: CFRunLoop,
    _ runLoopMode: CFString
)

// 在 DispatchQueue 上调度会话以接收回调（macOS 10.7+）
// 传入 nil 以取消调度
func DASessionSetDispatchQueue(
    _ session: DASession,
    _ queue: dispatch_queue_t?
)

// 从 RunLoop 取消调度会话
func DASessionUnscheduleFromRunLoop(
    _ session: DASession,
    _ runLoop: CFRunLoop,
    _ runLoopMode: CFString
)
```

### 数据类型

```swift
class DASession
```

> **注意**：调用者持有返回对象的引用，负责使用 `CFRelease()` 释放。

---

## 五、磁盘对象（DADisk.h）

`DADisk` 代表一个磁盘设备或卷。可通过 BSD 设备名、IOKit IOMedia 对象或卷挂载路径三种方式创建。

### 创建函数

```swift
// 通过 BSD 设备名创建（如 "disk0s2"）
func DADiskCreateFromBSDName(
    _ allocator: CFAllocator?,
    _ session: DASession,
    _ name: UnsafePointer<CChar>
) -> DADisk?

// 通过 I/O Kit IOMedia 对象创建
func DADiskCreateFromIOMedia(
    _ allocator: CFAllocator?,
    _ session: DASession,
    _ media: io_service_t
) -> DADisk?

// 通过卷挂载路径创建（如 "/"）（macOS 10.7+）
func DADiskCreateFromVolumePath(
    _ allocator: CFAllocator?,
    _ session: DASession,
    _ path: CFURL
) -> DADisk?
```

### 属性访问函数

```swift
// 获取磁盘的 Disk Arbitration 描述字典
// 注意：如果在注册回调的上下文中调用，描述是回调事件时的快照；
// 否则会联系 Disk Arbitration 获取最新描述
func DADiskCopyDescription(_ disk: DADisk) -> CFDictionary?

// 获取磁盘的 I/O Kit IOMedia 对象
func DADiskCopyIOMedia(_ disk: DADisk) -> io_service_t

// 获取该分区所属的整个磁盘对象
func DADiskCopyWholeDisk(_ disk: DADisk) -> DADisk?

// 获取磁盘的 BSD 设备名（如 "disk0s2"）
func DADiskGetBSDName(_ disk: DADisk) -> UnsafePointer<CChar>?

// 返回 DADisk 的 Core Foundation 类型 ID
func DADiskGetTypeID() -> CFTypeID
```

### 数据类型

```swift
class DADisk
```

> **注意**：通过 `Create` 或 `Copy` 函数获取的对象，调用者负责使用 `CFRelease()` 释放。

---

## 六、拒绝对象（DADissenter.h）

`DADissenter` 用于在审批回调中拒绝某个磁盘操作，包含状态码和可选的描述字符串。

### 函数列表

```swift
// 创建拒绝对象
func DADissenterCreate(
    _ allocator: CFAllocator?,
    _ status: DAReturn,         // 返回码
    _ string: CFString?          // 拒绝原因描述，传 nil 表示无原因
) -> DADissenter

// 获取拒绝对象的返回码
func DADissenterGetStatus(_ dissenter: DADissenter) -> DAReturn

// 获取拒绝对象的状态描述字符串
func DADissenterGetStatusString(_ dissenter: DADissenter) -> CFString?
```

### 数据类型

```swift
class DADissenter
```

---

## 七、核心磁盘操作（DiskArbitration.h）

### 7.1 磁盘声明（Claim）

声明对磁盘的独占访问权，防止其他客户端挂载、弹出该磁盘。常用于格式化工具、分区工具、备份软件等。

```swift
// 声明磁盘独占访问
func DADiskClaim(
    _ disk: DADisk,
    _ options: DADiskClaimOptions,
    _ release: DADiskClaimReleaseCallback?,   // 声明释放时的回调
    _ releaseContext: UnsafeMutableRawPointer?,
    _ callback: DADiskClaimCallback?,          // 声明完成时的回调
    _ callbackContext: UnsafeMutableRawPointer?
)

// 释放磁盘声明
func DADiskUnclaim(_ disk: DADisk)

// 检查磁盘是否已被声明
func DADiskIsClaimed(_ disk: DADisk) -> Bool
```

### 7.2 挂载操作

```swift
// 挂载卷（标准挂载路径）
func DADiskMount(
    _ disk: DADisk,
    _ path: CFURL?,              // 挂载路径，传 nil 使用默认路径
    _ options: DADiskMountOptions,
    _ callback: DADiskMountCallback?,
    _ context: UnsafeMutableRawPointer?
)

// 带参数的挂载（如 "-o noatime"）
func DADiskMountWithArguments(
    _ disk: DADisk,
    _ path: CFURL?,
    _ options: DADiskMountOptions,
    _ callback: DADiskMountCallback?,
    _ context: UnsafeMutableRawPointer?,
    _ arguments: UnsafeMutablePointer<Unmanaged<CFString>?>?
)
```

### 7.3 卸载操作

```swift
// 卸载卷
func DADiskUnmount(
    _ disk: DADisk,
    _ options: DADiskUnmountOptions,
    _ callback: DADiskUnmountCallback?,
    _ context: UnsafeMutableRawPointer?
)
```

### 7.4 弹出操作

```swift
// 弹出媒体
func DADiskEject(
    _ disk: DADisk,
    _ options: DADiskEjectOptions,
    _ callback: DADiskEjectCallback?,
    _ context: UnsafeMutableRawPointer?
)
```

### 7.5 重命名操作

```swift
// 重命名卷
func DADiskRename(
    _ disk: DADisk,
    _ name: CFString,
    _ options: DADiskRenameOptions,
    _ callback: DADiskRenameCallback?,
    _ context: UnsafeMutableRawPointer?
)
```

### 7.6 选项管理

```swift
// 获取磁盘的选项标志
func DADiskGetOptions(_ disk: DADisk) -> DADiskOptions

// 设置磁盘的选项标志
func DADiskSetOptions(
    _ disk: DADisk,
    _ options: DADiskOptions,
    _ value: Bool
) -> DAReturn
```

---

## 八、回调注册函数

以下函数用于注册各类事件监听器，所有回调均在指定的 RunLoop 或 DispatchQueue 上调用。

### 8.1 事件通知类

```swift
// 注册磁盘出现回调
func DARegisterDiskAppearedCallback(
    _ session: DASession,
    _ match: CFDictionary?,          // 匹配条件，传 nil 匹配所有磁盘
    _ callback: DADiskAppearedCallback,
    _ context: UnsafeMutableRawPointer?
)

// 注册磁盘消失回调
func DARegisterDiskDisappearedCallback(
    _ session: DASession,
    _ match: CFDictionary?,
    _ callback: DADiskDisappearedCallback,
    _ context: UnsafeMutableRawPointer?
)

// 注册磁盘描述变更回调
func DARegisterDiskDescriptionChangedCallback(
    _ session: DASession,
    _ match: CFDictionary?,
    _ keys: CFArray?,                 // 关注的键列表，传 nil 表示所有键
    _ callback: DADiskDescriptionChangedCallback,
    _ context: UnsafeMutableRawPointer?
)

// 注册磁盘探测回调（用于获取当前已存在的磁盘快照）
func DARegisterDiskPeekCallback(
    _ session: DASession,
    _ match: CFDictionary?,
    _ order: CFIndex,
    _ callback: DADiskPeekCallback,
    _ context: UnsafeMutableRawPointer?
)
```

### 8.2 审批拦截类

审批回调在对应操作发生前被调用，回调可以返回 `nil`（批准）或 `DADissenter`（拒绝）。

```swift
// 注册挂载审批回调
func DARegisterDiskMountApprovalCallback(
    _ session: DASession,
    _ match: CFDictionary?,
    _ callback: DADiskMountApprovalCallback,
    _ context: UnsafeMutableRawPointer?
)

// 注册卸载审批回调
func DARegisterDiskUnmountApprovalCallback(
    _ session: DASession,
    _ match: CFDictionary?,
    _ callback: DADiskUnmountApprovalCallback,
    _ context: UnsafeMutableRawPointer?
)

// 注册弹出审批回调
func DARegisterDiskEjectApprovalCallback(
    _ session: DASession,
    _ match: CFDictionary?,
    _ callback: DADiskEjectApprovalCallback,
    _ context: UnsafeMutableRawPointer?
)
```

### 8.3 取消注册

```swift
// 取消注册已注册的回调函数
func DAUnregisterCallback(
    _ session: DASession,
    _ callback: UnsafeMutableRawPointer,    // 已注册的回调函数指针
    _ context: UnsafeMutableRawPointer?     // 注册时传入的上下文指针
)
```

---

## 九、回调类型（Callback Type Aliases）

所有回调类型的完整 Swift 签名：

### 9.1 事件通知回调

```swift
// 磁盘出现回调
typealias DADiskAppearedCallback = (DADisk, UnsafeMutableRawPointer?) -> Void

// 磁盘消失回调
typealias DADiskDisappearedCallback = (DADisk, UnsafeMutableRawPointer?) -> Void

// 磁盘描述变更回调（keys 为变更的键列表）
typealias DADiskDescriptionChangedCallback = (DADisk, CFArray, UnsafeMutableRawPointer?) -> Void

// 磁盘探测回调
typealias DADiskPeekCallback = (DADisk, UnsafeMutableRawPointer?) -> Void
```

### 9.2 操作完成回调

```swift
// 挂载完成回调（disk 为挂载后的磁盘，error 为错误码）
typealias DADiskMountCallback = (DADisk, DAReturn, UnsafeMutableRawPointer?) -> Void

// 卸载完成回调
typealias DADiskUnmountCallback = (DADisk, DAReturn, UnsafeMutableRawPointer?) -> Void

// 弹出完成回调
typealias DADiskEjectCallback = (DADisk, DAReturn, UnsafeMutableRawPointer?) -> Void

// 重命名完成回调
typealias DADiskRenameCallback = (DADisk, DAReturn, UnsafeMutableRawPointer?) -> Void

// 声明完成回调
typealias DADiskClaimCallback = (DADisk, DAReturn, UnsafeMutableRawPointer?) -> Void

// 声明释放回调（当声明的磁盘需要被释放时调用）
typealias DADiskClaimReleaseCallback = (DADisk, UnsafeMutableRawPointer?) -> DAReturn
```

### 9.3 审批回调

审批回调**返回 `nil` 表示批准**，返回 `DADissenter` 表示拒绝。

```swift
// 挂载审批回调
typealias DADiskMountApprovalCallback = (DADisk, UnsafeMutableRawPointer?) -> Unmanaged<DADissenter>?

// 卸载审批回调
typealias DADiskUnmountApprovalCallback = (DADisk, UnsafeMutableRawPointer?) -> Unmanaged<DADissenter>?

// 弹出审批回调
typealias DADiskEjectApprovalCallback = (DADisk, UnsafeMutableRawPointer?) -> Unmanaged<DADissenter>?
```

> **注意**：审批回调中返回的 `DADissenter` 对象，调用者负责使用 `CFRelease()` 释放。

---

## 十、选项数据类型（Data Types）

所有选项类型本质上都是整数位掩码的别名：

```swift
typealias DADiskClaimOptions = Int      // DADiskClaim() 的选项
typealias DADiskEjectOptions = Int      // DADiskEject() 的选项
typealias DADiskMountOptions = Int      // DADiskMount() 的选项
typealias DADiskOptions = Int           // DADiskGetOptions() / DADiskSetOptions() 的选项
typealias DADiskRenameOptions = Int     // DADiskRename() 的选项
typealias DADiskUnmountOptions = Int    // DADiskUnmount() 的选项
typealias DAReturn = mach_error_t       // 返回码
```

### 已知选项值（全局变量）

```swift
var kDADiskClaimOptionDefault: Int    // 默认声明选项
var kDADiskEjectOptionDefault: Int    // 默认弹出选项
var kDADiskMountOptionNoFollow: Int   // 挂载时不跟随符号链接
```

---

## 十一、返回码（DAReturn）

```swift
typealias DAReturn = mach_error_t
```

`DAReturn` 是 `mach_error_t` 的别名，用于表示操作结果。常见值包括：
- `0` / `kDAReturnSuccess` — 操作成功
- 非零值 — 表示某种错误或拒绝状态

---

## 十二、磁盘描述属性键（Description Keys）

通过 `DADiskCopyDescription()` 获取的字典包含以下键。这些键也用于回调注册时的 `match` 匹配字典。

### 12.1 卷信息键

| 键常量 | 类型 | 说明 |
|--------|------|------|
| `kDADiskDescriptionVolumeKindKey` | `CFString` | 卷类型（如 `hfs`、`apfs`、`msdos`） |
| `kDADiskDescriptionVolumeMountableKey` | `CFBoolean` | 卷是否可挂载 |
| `kDADiskDescriptionVolumeNameKey` | `CFString` | 卷名称 |
| `kDADiskDescriptionVolumeNetworkKey` | `CFBoolean` | 是否为网络卷 |
| `kDADiskDescriptionVolumePathKey` | `CFURL` | 卷的挂载路径（已挂载时） |
| `kDADiskDescriptionVolumeUUIDKey` | `CFUUID` | 卷的 UUID |
| `kDADiskDescriptionVolumeTypeKey` | `CFString` | 卷类型标识 |

### 12.2 媒体信息键

| 键常量 | 类型 | 说明 |
|--------|------|------|
| `kDADiskDescriptionMediaBlockSizeKey` | `CFNumber` | 逻辑块大小 |
| `kDADiskDescriptionMediaBSDMajorKey` | `CFNumber` | BSD 主设备号 |
| `kDADiskDescriptionMediaBSDMinorKey` | `CFNumber` | BSD 次设备号 |
| `kDADiskDescriptionMediaBSDNameKey` | `CFString` | BSD 设备名（如 `disk0s2`） |
| `kDADiskDescriptionMediaBSDUnitKey` | `CFNumber` | BSD 单元号 |
| `kDADiskDescriptionMediaContentKey` | `CFString` | 内容类型（如 `Apple_APFS`、`GUID_partition_scheme`） |
| `kDADiskDescriptionMediaEjectableKey` | `CFBoolean` | 媒体是否可弹出 |
| `kDADiskDescriptionMediaEncryptedKey` | `CFBoolean` | 媒体是否加密 |
| `kDADiskDescriptionMediaEncryptionDetailKey` | `CFString` | 加密详情 |
| `kDADiskDescriptionMediaIconKey` | `CFDictionary` | 媒体图标 |
| `kDADiskDescriptionMediaKindKey` | `CFString` | 媒体类型标识 |
| `kDADiskDescriptionMediaLeafKey` | `CFBoolean` | 是否为叶子节点（无分区） |
| `kDADiskDescriptionMediaNameKey` | `CFString` | 媒体名称 |
| `kDADiskDescriptionMediaPathKey` | `CFString` | I/O Kit 路径 |
| `kDADiskDescriptionMediaRemovableKey` | `CFBoolean` | 是否可移除 |
| `kDADiskDescriptionMediaSizeKey` | `CFNumber` | 媒体总大小（字节） |
| `kDADiskDescriptionMediaTypeKey` | `CFString` | 媒体类型（如 `DVD`、`CD`、`Generic`） |
| `kDADiskDescriptionMediaUUIDKey` | `CFUUID` | 媒体 UUID |
| `kDADiskDescriptionMediaWholeKey` | `CFBoolean` | 是否为整盘 |
| `kDADiskDescriptionMediaWritableKey` | `CFBoolean` | 是否可写 |

### 12.3 设备信息键

| 键常量 | 类型 | 说明 |
|--------|------|------|
| `kDADiskDescriptionBusNameKey` | `CFString` | 总线名称（如 `USB`、`SATA`） |
| `kDADiskDescriptionBusPathKey` | `CFString` | 总线路径/拓扑 |
| `kDADiskDescriptionDeviceGUIDKey` | `CFString` | 设备 GUID |
| `kDADiskDescriptionDeviceInternalKey` | `CFBoolean` | 是否为内置设备 |
| `kDADiskDescriptionDeviceModelKey` | `CFString` | 设备型号字符串 |
| `kDADiskDescriptionDevicePathKey` | `CFString` | 设备 I/O Kit 路径 |
| `kDADiskDescriptionDeviceProtocolKey` | `CFString` | 协议（如 `USB`、`SATA`、`NVMe`） |
| `kDADiskDescriptionDeviceRevisionKey` | `CFString` | 固件版本 |
| `kDADiskDescriptionDeviceUnitKey` | `CFNumber` | 单元号 |
| `kDADiskDescriptionDeviceVendorKey` | `CFString` | 厂商字符串 |
| `kDADiskDescriptionDeviceTDMLockedKey` | `CFBoolean` | 是否处于目标磁盘模式锁定 |

### 12.4 其他键（新增）

```swift
// FSKIt 前缀（macOS 较新版本）
let kDADiskDescriptionFSKitPrefix: CFString

// 修复运行中键（macOS 较新版本）
let kDADiskDescriptionRepairRunningKey: CFString
```

---

## 十三、审批会话（DAApprovalSession）— 仅 C/ObjC

这部分 API **没有 Swift 覆盖层**，只能通过 C 接口调用。审批会话是专门用于审批回调的会话类型。

```c
// 创建审批会话
extern DAApprovalSessionRef DAApprovalSessionCreate(CFAllocatorRef allocator);

// 获取类型 ID
extern CFTypeID DAApprovalSessionGetTypeID(void);

// 在 RunLoop 上调度
extern void DAApprovalSessionScheduleWithRunLoop(
    DAApprovalSessionRef session,
    CFRunLoopRef runLoop,
    CFStringRef runLoopMode
);

// 从 RunLoop 取消调度
extern void DAApprovalSessionUnscheduleFromRunLoop(
    DAApprovalSessionRef session,
    CFRunLoopRef runLoop,
    CFStringRef runLoopMode
);
```

> **说明**：`DAApprovalSession` 与 `DASession` 是独立的类型。审批回调注册需要审批会话，而普通的事件监听使用标准会话。

---

## 十四、已弃用的常量（Articles）

以下常量已被标记为弃用（Deprecated），并提供了替代方案：

| 弃用常量 | 替代方案 |
|----------|----------|
| `kDADiskOptionEjectUponLogout` | 使用 `DADiskEject()` 在注销时手动弹出 |
| `kDADiskOptionMountAutomatic` | 使用 `DADiskMountApprovalCallback()` 替代 |
| `kDADiskOptionMountAutomaticNoDefer` | 使用 `DADiskMount()` 替代 |
| `kDADiskOptionPrivate` | 使用 `DADiskMountWithArguments()` 的 `"nobrowse"` 参数替代 |

---

## 十五、典型使用流程

### 监控磁盘插入

```swift
import DiskArbitration

// 1. 创建会话
let session = DASessionCreate(kCFAllocatorDefault)!

// 2. 调度到 RunLoop
DASessionScheduleWithRunLoop(session, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)

// 3. 注册磁盘出现回调
DARegisterDiskAppearedCallback(session, nil, { (disk, context) in
    if let desc = DADiskCopyDescription(disk) {
        if let name = CFDictionaryGetValue(desc, 
            Unmanaged.passUnretained(kDADiskDescriptionVolumeNameKey).toOpaque()) {
            print("磁盘出现: \(name)")
        }
    }
}, nil)

// 4. 运行主循环
CFRunLoopRun()
```

### 程序化挂载卷

```swift
let session = DASessionCreate(kCFAllocatorDefault)!
DASessionScheduleWithRunLoop(session, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)

// 通过 BSD 名创建磁盘对象
let bsdName = "disk2s1"
let disk = bsdName.withCString { ptr in
    DADiskCreateFromBSDName(kCFAllocatorDefault, session, ptr)
}!

// 异步挂载
DADiskMount(disk, nil, 0, { (disk, error, context) in
    if error == 0 {
        print("挂载成功")
    } else {
        print("挂载失败: \(error)")
    }
}, nil)
```

### 阻止特定卷挂载（审批拦截）

```swift
let session = DASessionCreate(kCFAllocatorDefault)!
DASessionScheduleWithRunLoop(session, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)

// 注册挂载审批回调
DARegisterDiskMountApprovalCallback(session, nil, { (disk, context) in
    // 检查卷名，拒绝挂载名为 "NO_MOUNT" 的卷
    if let desc = DADiskCopyDescription(disk) {
        // ... 检查逻辑 ...
        let dissenter = DADissenterCreate(kCFAllocatorDefault, 1, "不允许挂载" as CFString)
        return Unmanaged.passRetained(dissenter)
    }
    // 批准挂载
    return nil
}, nil)
```

---

## 十六、框架依赖

DiskArbitration 的头文件依赖关系：

```
DiskArbitration.h
├── CoreFoundation/CoreFoundation.h
├── DiskArbitration/DADisk.h
│   ├── CoreFoundation/CoreFoundation.h
│   ├── IOKit/IOKitLib.h
│   └── DiskArbitration/DASession.h
│       └── CoreFoundation/CoreFoundation.h
├── DiskArbitration/DADissenter.h
│   ├── mach/error.h
│   └── CoreFoundation/CoreFoundation.h
└── DiskArbitration/DASession.h
    └── CoreFoundation/CoreFoundation.h
```

---

## 十七、参考链接

- [Disk Arbitration 主文档](https://developer.apple.com/documentation/diskarbitration)
- [DADisk.h](https://developer.apple.com/documentation/diskarbitration/dadisk-h)
- [DASession.h](https://developer.apple.com/documentation/diskarbitration/dasession-h)
- [DADissenter.h](https://developer.apple.com/documentation/diskarbitration/dadissenter-h)
- [DiskArbitration.h](https://developer.apple.com/documentation/diskarbitration/diskarbitration-h)
- [DiskArbitration Constants](https://developer.apple.com/documentation/diskarbitration/diskarbitration-constants)
- [DiskArbitration Data Types](https://developer.apple.com/documentation/diskarbitration/diskarbitration-data-types)
- [DiskArbitration Enumerations](https://developer.apple.com/documentation/diskarbitration/diskarbitration-enumerations)
- [DiskArbitration Functions](https://developer.apple.com/documentation/diskarbitration/diskarbitration-functions)
- [DAReturn](https://developer.apple.com/documentation/diskarbitration/dareturn)

---

> **生成时间**: 2026-05-29
> **文档版本**: 基于 macOS 10.4+ / Mac Catalyst 13.0+ 最新文档
