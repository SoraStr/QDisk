import Foundation

/// Localization engine supporting English, Simplified Chinese,
/// Traditional Chinese, and Japanese.
///
/// Usage:
/// ```swift
/// Text(L10n.refresh)
/// Text(L10n.attr(.criticalWarning))
/// ```
public enum L10n {

    // MARK: - Supported languages

    public enum Language: String, CaseIterable {
        case en       = "en"
        case zhHans   = "zh-Hans"
        case zhHant   = "zh-Hant"
        case ja       = "ja"

        public var displayName: String {
            switch self {
            case .en:     return "English"
            case .zhHans: return "简体中文"
            case .zhHant: return "繁體中文"
            case .ja:     return "日本語"
            }
        }
    }

    /// Current language, defaults to system locale when supported,
    /// otherwise falls back to English.
    public static var current: Language = {
        let id = Locale.current.identifier
        // Try exact match first
        if let lang = Language(rawValue: id) { return lang }
        // Try language-only match
        let langCode = Locale.current.language.languageCode?.identifier ?? ""
        switch langCode {
        case "zh":
            // Distinguish simplified vs traditional by script or region
            if id.contains("Hant") || id.contains("TW") || id.contains("HK") || id.contains("MO") {
                return .zhHant
            }
            return .zhHans
        case "ja": return .ja
        default:   return .en
        }
    }()

    // MARK: - Lookup

    public static func setLanguage(_ language: Language) {
        Self.current = language
    }

    /// Get localized string for the given key.
    public static subscript(key: String) -> String {
        return translations[key]?[current] ?? translations[key]?[.en] ?? key
    }

    // MARK: - Common keys

    public static var appName: String { self["app.name"] }
    public static var refresh: String { self["app.refresh"] }
    public static var noDisksFound: String { self["disk.none.title"] }
    public static var noStorageDevices: String { self["disk.none.desc"] }
    public static var scanningDisks: String { self["disk.scanning"] }
    public static var selectDisk: String { self["disk.select"] }
    public static var noSMART: String { self["disk.noSMART"] }
    public static var model: String { self["disk.model"] }
    public static var serial: String { self["disk.serial"] }
    public static var capacity: String { self["disk.capacity"] }
    public static var deviceProtocol: String { self["disk.protocol"] }
    public static var temperature: String { self["disk.temperature"] }
    public static var internalDisk: String { self["disk.internal"] }
    public static var externalDisk: String { self["disk.external"] }
    public static var smartAttributes: String { self["smart.title"] }
    public static var showRawValues: String { self["smart.showRaw"] }
    public static var loadSMARTAttributes: String { self["smart.load"] }
    public static var smartNotSupported: String { self["smart.notSupported"] }
    public static var loadingSMART: String { self["smart.loading"] }
    public static var idHeader: String { self["table.id"] }
    public static var nameHeader: String { self["table.name"] }
    public static var curHeader: String { self["table.cur"] }
    public static var worstHeader: String { self["table.worst"] }
    public static var threshHeader: String { self["table.thresh"] }
    public static var rawValueHeader: String { self["table.raw"] }
    public static var statusHeader: String { self["table.status"] }

    // MARK: - Status labels

    public static var statusOK: String { self["status.ok"] }
    public static var statusWarn: String { self["status.warn"] }
    public static var statusFail: String { self["status.fail"] }
    public static var statusDash: String { self["status.dash"] }
    public static var statusPassed: String { self["status.passed"] }
    public static var statusFailing: String { self["status.failing"] }
    public static var statusUnknown: String { self["status.unknown"] }
    public static var statusUnsupported: String { self["status.unsupported"] }
    public static var statusVerified: String { self["status.verified"] }

    // MARK: - NVMe SMART attribute names

    public static func attr(_ key: String) -> String { self[key] }

    public static var attrCriticalWarning:     String { self["attr.criticalWarning"] }
    public static var attrTemperature:         String { self["attr.temperature"] }
    public static var attrAvailableSpare:      String { self["attr.availableSpare"] }
    public static var attrAvailableSpareThr:   String { self["attr.availableSpareThresh"] }
    public static var attrPercentageUsed:      String { self["attr.percentageUsed"] }
    public static var attrDataUnitsRead:       String { self["attr.dataUnitsRead"] }
    public static var attrDataUnitsWritten:    String { self["attr.dataUnitsWritten"] }
    public static var attrHostReadCommands:    String { self["attr.hostReadCommands"] }
    public static var attrHostWriteCommands:   String { self["attr.hostWriteCommands"] }
    public static var attrCtrlBusyTime:        String { self["attr.ctrlBusyTime"] }
    public static var attrPowerCycles:         String { self["attr.powerCycles"] }
    public static var attrPowerOnHours:        String { self["attr.powerOnHours"] }
    public static var attrUnsafeShutdowns:     String { self["attr.unsafeShutdowns"] }
    public static var attrMediaErrors:         String { self["attr.mediaErrors"] }
    public static var attrErrorLogEntries:     String { self["attr.errorLogEntries"] }
    public static var attrSmartSupport:        String { self["attr.smartSupport"] }
    public static var attrNandHealth:          String { self["attr.nandHealth"] }
    public static var attrFirmwareRevision:    String { self["attr.firmwareRev"] }
    public static var attrNvmeRevision:        String { self["attr.nvmeRev"] }
    public static var attrThermalThrottling:   String { self["attr.thermalThrottling"] }
    public static var attrLifeUsed:            String { self["attr.lifeUsed"] }
    public static var attrWarningTempTime:     String { self["attr.warningTempTime"] }
    public static var attrCriticalTempTime:    String { self["attr.criticalTempTime"] }
    public static var attrTempSensor:          String { self["attr.tempSensor"] }
    public static var attrModelNumber:         String { self["attr.modelNumber"] }
    public static var attrSerialNumber:        String { self["attr.serialNumber"] }

    // MARK: - Fallback messages

    public static var noAttributesAccessible:  String { self["fallback.noAttributes"] }
    public static var needRoot:                String { self["fallback.needRoot"] }
    public static var runWithSudo:             String { self["fallback.runWithSudo"] }

    // MARK: - Translation table

    private static let translations: [String: [Language: String]] = [
        // ---- App ----
        "app.name": [
            .en: "QDisk", .zhHans: "QDisk", .zhHant: "QDisk", .ja: "QDisk",
        ],
        "app.refresh": [
            .en: "Refresh", .zhHans: "刷新", .zhHant: "重新整理", .ja: "更新",
        ],

        // ---- Disk list ----
        "disk.none.title": [
            .en: "No Disks Found",
            .zhHans: "未找到磁盘",
            .zhHant: "未找到磁碟",
            .ja: "ディスクが見つかりません",
        ],
        "disk.none.desc": [
            .en: "No storage devices detected. Click Refresh to scan again.",
            .zhHans: "未检测到存储设备，点击刷新重新扫描。",
            .zhHant: "未檢測到存儲設備，點擊重新整理重新掃描。",
            .ja: "ストレージデバイスが検出されませんでした。「更新」をクリックして再スキャンしてください。",
        ],
        "disk.scanning": [
            .en: "Scanning disks…",
            .zhHans: "正在扫描磁盘…",
            .zhHant: "正在掃描磁碟…",
            .ja: "ディスクをスキャン中…",
        ],
        "disk.select": [
            .en: "Select a disk",
            .zhHans: "选择一个磁盘",
            .zhHant: "選擇一個磁碟",
            .ja: "ディスクを選択してください",
        ],
        "disk.noSMART": [
            .en: "No SMART", .zhHans: "无SMART", .zhHant: "無SMART", .ja: "SMARTなし",
        ],

        // ---- Disk info ----
        "disk.model": [
            .en: "Model", .zhHans: "型号", .zhHant: "型號", .ja: "モデル",
        ],
        "disk.serial": [
            .en: "Serial", .zhHans: "序列号", .zhHant: "序號", .ja: "シリアル番号",
        ],
        "disk.capacity": [
            .en: "Capacity", .zhHans: "容量", .zhHant: "容量", .ja: "容量",
        ],
        "disk.protocol": [
            .en: "Protocol", .zhHans: "协议", .zhHant: "協定", .ja: "プロトコル",
        ],
        "disk.temperature": [
            .en: "Temperature", .zhHans: "温度", .zhHant: "溫度", .ja: "温度",
        ],
        "disk.internal": [
            .en: "Internal", .zhHans: "内置", .zhHant: "內建", .ja: "内蔵",
        ],
        "disk.external": [
            .en: "External", .zhHans: "外置", .zhHant: "外接", .ja: "外部",
        ],

        // ---- SMART section ----
        "smart.title": [
            .en: "SMART Attributes",
            .zhHans: "SMART 属性",
            .zhHant: "SMART 屬性",
            .ja: "SMART 属性",
        ],
        "smart.showRaw": [
            .en: "Show raw values",
            .zhHans: "显示原始值",
            .zhHant: "顯示原始值",
            .ja: "RAW値を表示",
        ],
        "smart.load": [
            .en: "Load SMART Attributes",
            .zhHans: "加载 SMART 属性",
            .zhHant: "載入 SMART 屬性",
            .ja: "SMART 属性を読み込む",
        ],
        "smart.notSupported": [
            .en: "SMART Not Supported",
            .zhHans: "不支持 SMART",
            .zhHant: "不支援 SMART",
            .ja: "SMART非対応",
        ],
        "smart.loading": [
            .en: "Loading SMART attributes…",
            .zhHans: "正在加载 SMART 属性…",
            .zhHant: "正在載入 SMART 屬性…",
            .ja: "SMART 属性を読み込み中…",
        ],

        // ---- Table headers ----
        "table.id": [
            .en: "ID", .zhHans: "ID", .zhHant: "ID", .ja: "ID",
        ],
        "table.name": [
            .en: "Name", .zhHans: "名称", .zhHant: "名稱", .ja: "名前",
        ],
        "table.cur": [
            .en: "Cur", .zhHans: "当前", .zhHant: "當前", .ja: "現在",
        ],
        "table.worst": [
            .en: "Worst", .zhHans: "最差", .zhHant: "最差", .ja: "最悪",
        ],
        "table.thresh": [
            .en: "Thresh", .zhHans: "阈值", .zhHant: "閾值", .ja: "閾値",
        ],
        "table.raw": [
            .en: "Raw Value", .zhHans: "原始值", .zhHant: "原始值", .ja: "RAW値",
        ],
        "table.status": [
            .en: "Status", .zhHans: "状态", .zhHant: "狀態", .ja: "状態",
        ],

        // ---- Status labels ----
        "status.ok": [
            .en: "OK", .zhHans: "正常", .zhHant: "正常", .ja: "正常",
        ],
        "status.warn": [
            .en: "Warn", .zhHans: "警告", .zhHant: "警告", .ja: "警告",
        ],
        "status.fail": [
            .en: "Fail", .zhHans: "故障", .zhHant: "故障", .ja: "故障",
        ],
        "status.dash": [
            .en: "—", .zhHans: "—", .zhHant: "—", .ja: "—",
        ],
        "status.passed": [
            .en: "Verified", .zhHans: "正常", .zhHant: "正常", .ja: "正常",
        ],
        "status.failing": [
            .en: "Failing", .zhHans: "故障", .zhHant: "故障", .ja: "故障",
        ],
        "status.unknown": [
            .en: "Unknown", .zhHans: "未知", .zhHant: "未知", .ja: "不明",
        ],
        "status.unsupported": [
            .en: "Unsupported", .zhHans: "不支持", .zhHant: "不支援", .ja: "非対応",
        ],
        "status.verified": [
            .en: "Verified", .zhHans: "已验证", .zhHant: "已驗證", .ja: "検証済",
        ],

        // ---- NVMe SMART attributes ----
        "attr.criticalWarning": [
            .en: "Critical Warning",
            .zhHans: "严重警告",
            .zhHant: "嚴重警告",
            .ja: "クリティカル警告",
        ],
        "attr.temperature": [
            .en: "Temperature",
            .zhHans: "温度",
            .zhHant: "溫度",
            .ja: "温度",
        ],
        "attr.availableSpare": [
            .en: "Available Spare",
            .zhHans: "可用备用空间",
            .zhHant: "可用備用空間",
            .ja: "予備領域",
        ],
        "attr.availableSpareThresh": [
            .en: "Available Spare Threshold",
            .zhHans: "备用空间阈值",
            .zhHant: "備用空間閾值",
            .ja: "予備領域閾値",
        ],
        "attr.percentageUsed": [
            .en: "Percentage Used",
            .zhHans: "已用寿命百分比",
            .zhHant: "已用壽命百分比",
            .ja: "使用率",
        ],
        "attr.dataUnitsRead": [
            .en: "Data Units Read",
            .zhHans: "读取数据单元",
            .zhHant: "讀取資料單元",
            .ja: "読込データ単位",
        ],
        "attr.dataUnitsWritten": [
            .en: "Data Units Written",
            .zhHans: "写入数据单元",
            .zhHant: "寫入資料單元",
            .ja: "書込データ単位",
        ],
        "attr.hostReadCommands": [
            .en: "Host Read Commands",
            .zhHans: "主机读取命令",
            .zhHant: "主機讀取命令",
            .ja: "ホスト読込コマンド",
        ],
        "attr.hostWriteCommands": [
            .en: "Host Write Commands",
            .zhHans: "主机写入命令",
            .zhHant: "主機寫入命令",
            .ja: "ホスト書込コマンド",
        ],
        "attr.ctrlBusyTime": [
            .en: "Controller Busy Time",
            .zhHans: "控制器繁忙时间",
            .zhHant: "控制器忙碌時間",
            .ja: "コントローラビジー時間",
        ],
        "attr.powerCycles": [
            .en: "Power Cycles",
            .zhHans: "通电次数",
            .zhHant: "通電次數",
            .ja: "電源サイクル",
        ],
        "attr.powerOnHours": [
            .en: "Power On Hours",
            .zhHans: "通电时间",
            .zhHant: "通電時間",
            .ja: "電源投入時間",
        ],
        "attr.unsafeShutdowns": [
            .en: "Unsafe Shutdowns",
            .zhHans: "非正常关机次数",
            .zhHant: "非正常關機次數",
            .ja: "不安全シャットダウン",
        ],
        "attr.mediaErrors": [
            .en: "Media Errors",
            .zhHans: "介质错误",
            .zhHant: "媒體錯誤",
            .ja: "メディアエラー",
        ],
        "attr.errorLogEntries": [
            .en: "Error Log Entries",
            .zhHans: "错误日志条目",
            .zhHant: "錯誤日誌條目",
            .ja: "エラーログエントリ",
        ],
        "attr.smartSupport": [
            .en: "SMART Support",
            .zhHans: "SMART 支持",
            .zhHant: "SMART 支援",
            .ja: "SMART 対応",
        ],
        "attr.nandHealth": [
            .en: "NAND Health",
            .zhHans: "NAND 健康状态",
            .zhHant: "NAND 健康狀態",
            .ja: "NAND 健康状態",
        ],
        "attr.firmwareRev": [
            .en: "Firmware Revision",
            .zhHans: "固件版本",
            .zhHant: "韌體版本",
            .ja: "ファームウェア",
        ],
        "attr.nvmeRev": [
            .en: "NVMe Revision",
            .zhHans: "NVMe 版本",
            .zhHant: "NVMe 版本",
            .ja: "NVMe バージョン",
        ],
        "attr.thermalThrottling": [
            .en: "Thermal Throttling",
            .zhHans: "热量节流",
            .zhHant: "熱量節流",
            .ja: "サーマルスロットリング",
        ],
        "attr.lifeUsed": [
            .en: "Life Used",
            .zhHans: "已用寿命",
            .zhHant: "已用壽命",
            .ja: "寿命使用率",
        ],
        "attr.warningTempTime": [
            .en: "Warning Temperature Time",
            .zhHans: "警告温度时间",
            .zhHant: "警告溫度時間",
            .ja: "警告温度時間",
        ],
        "attr.criticalTempTime": [
            .en: "Critical Temperature Time",
            .zhHans: "严重温度时间",
            .zhHant: "嚴重溫度時間",
            .ja: "危険温度時間",
        ],
        "attr.tempSensor": [
            .en: "Temperature Sensor",
            .zhHans: "温度传感器",
            .zhHant: "溫度感測器",
            .ja: "温度センサー",
        ],
        "attr.modelNumber": [
            .en: "Model Number",
            .zhHans: "型号", .zhHant: "型號", .ja: "モデル番号",
        ],
        "attr.serialNumber": [
            .en: "Serial Number",
            .zhHans: "序列号", .zhHant: "序號", .ja: "シリアル番号",
        ],

        // ---- Fallback ----
        "fallback.noAttributes": [
            .en: "No SMART attributes accessible",
            .zhHans: "无法读取 SMART 属性",
            .zhHant: "無法讀取 SMART 屬性",
            .ja: "SMART 属性にアクセスできません",
        ],
        "fallback.needRoot": [
            .en: "Root privileges required for detailed SMART data",
            .zhHans: "需要 root 权限才能读取详细 SMART 数据",
            .zhHant: "需要 root 權限才能讀取詳細 SMART 資料",
            .ja: "詳細な SMART データには root 権限が必要です",
        ],
        "fallback.runWithSudo": [
            .en: "Run with sudo for full SMART attributes",
            .zhHans: "请以 sudo 运行获取完整 SMART 属性",
            .zhHant: "請以 sudo 執行獲取完整 SMART 屬性",
            .ja: "完全な SMART 属性を取得するには sudo で実行してください",
        ],
    ]
}
