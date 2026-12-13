import Foundation

/// Tiny in-code string table so the language can be switched inside the app without a restart.
/// Reading `Settings.shared.resolvedLanguage` inside a SwiftUI body makes the view refresh on change.
func t(_ key: String, _ args: CVarArg...) -> String {
    let lang = Settings.shared.resolvedLanguage
    let pair = L10n.table[key]
    let format = (lang == .tr ? pair?.tr : pair?.en) ?? key
    return args.isEmpty ? format : String(format: format, locale: L10n.locale, arguments: args)
}

enum L10n {
    static var locale: Locale { Locale(identifier: Settings.shared.resolvedLanguage == .tr ? "tr_TR" : "en_US") }

    static func bytes(_ b: UInt64) -> String {
        let gb = Double(b) / 1_073_741_824
        if gb >= 1 { return String(format: "%.1f GB", locale: locale, gb) }
        let mb = Double(b) / 1_048_576
        return String(format: "%.0f MB", locale: locale, mb)
    }

    static func percent(_ fraction: Double) -> String {
        let n = Int((fraction * 100).rounded())
        return Settings.shared.resolvedLanguage == .tr ? "%\(n)" : "\(n)%"
    }

    static func duration(_ seconds: TimeInterval) -> String {
        if seconds < 60 { return t("dur.sec", Int(seconds)) }
        let m = Int(seconds / 60)
        if m < 60 { return t("dur.min", m) }
        let h = m / 60
        if h < 24 { return t("dur.hour", h) }
        return t("dur.day", h / 24)
    }

    static let table: [String: (tr: String, en: String)] = [
        // Overview
        "pressure.normal": ("Memory pressure: normal", "Memory pressure normal"),
        "pressure.warning": ("Memory pressure: yüksek", "Memory pressure elevated"),
        "pressure.critical": ("Memory pressure: kritik", "Memory pressure critical"),
        "used.total": ("/ %@ kullanımda", "of %@ in use"),
        "used.of": ("%@ / %@ kullanımda", "%@ of %@ in use"),
        "swap": ("Swap: %@", "Swap: %@"),
        "compressed": ("Compressed: %@", "Compressed: %@"),
        "overview": ("Genel Bakış", "Overview"),
        "apps": ("Uygulamalar", "Apps"),
        "top.apps": ("En çok kullananlar", "Top apps"),
        "all.apps": ("Tüm uygulamalar", "All apps"),
        "warnings": ("Uyarılar", "Warnings"),

        // Row status
        "status.audio": ("Ses çalıyor", "Playing audio"),
        "status.mic": ("Mikrofon kullanıyor", "Using microphone"),
        "status.front": ("Şu an kullanılıyor", "In use now"),
        "status.busy": ("Çalışıyor (%%%.0f CPU)", "Working (%.0f%% CPU)"),
        "status.idle": ("%@ boşta", "Idle %@"),
        "status.never": ("Asla kapatılmaz", "Never closed"),
        "processes": ("%d işlem", "%d processes"),
        "dur.sec": ("%d sn", "%d s"),
        "dur.min": ("%d dk", "%d min"),
        "dur.hour": ("%d sa", "%d h"),
        "dur.day": ("%d gün", "%d d"),

        // Row actions
        "action.quit": ("Kapat", "Quit"),
        "action.restart": ("Yeniden başlat", "Restart"),
        "action.never": ("Bunu asla kapatma", "Never close this"),
        "action.allow": ("Otomatik kapatılabilir", "Allow auto-close"),

        // Background section
        "bg.title": ("Sistem ve arka plan", "System & background"),
        "bg.subtitle": ("Kapatılamaz · macOS ve arka plan işlemleri", "Can't be closed · macOS and background tasks"),
        "bg.kernel": ("macOS çekirdeği", "macOS kernel"),
        "bg.kernel.sub": ("Sürücüler ve sistem, boşaltılamaz", "Drivers and system, can't be freed"),
        "bg.compressed": ("Compressed memory", "Compressed memory"),
        "bg.compressed.sub": ("macOS'un yer açmak için sıkıştırdığı", "Squeezed by macOS to save space"),
        "bg.more": ("Diğer sistem işlemleri", "Other system processes"),
        "bg.more.sub": ("Yönetici izni gerektirenler dahil", "Including ones that need admin rights to read"),

        // Tooltips
        "tip.quit": ("%@ uygulamasını kapat (⌘Q gibi, zorlamadan)", "Quit %@ (like ⌘Q, never forced)"),
        "tip.restart": ("%@ uygulamasını kapatıp yeniden aç, belleği boşaltır", "Quit and reopen %@ to free its memory"),
        "tip.log": ("Kayıt", "Log"),
        "tip.power": ("Hafif'ten çık (izleme durur)", "Quit Hafif (stops monitoring)"),
        "tip.back.overview": ("Genel Bakış'a dön", "Back to Overview"),

        // Footer
        "today.stats": ("Bugün: %d kapatıldı, %@ boşaltıldı", "Today: %d closed, %@ freed"),
        "today.none": ("Bugün henüz bir şey kapatılmadı", "Nothing closed today yet"),
        "pause.today": ("Bugün hiçbir şeyi kapatma", "Don't close anything today"),
        "trial.banner": ("Deneme haftası: %d gün kaldı. Sadece kaydediyor, hiçbir şeyi kapatmıyor.", "Trial week: %d days left. Only recording, closing nothing."),
        "settings": ("Ayarlar", "Settings"),
        "log": ("Kayıt", "Log"),
        "about": ("Hakkında", "About"),
        "quit.app": ("Hafif'ten çık", "Quit Hafif"),
        "back": ("Geri", "Back"),

        // Warnings
        "warn.leak": ("%@ sürekli büyüyor: son %d dakikada +%@. Memory leak olabilir.", "%1$@ keeps growing: +%3$@ in %2$d min. Possible memory leak."),
        "warn.runaway": ("%@ %d dakikadır %%%.0f CPU kullanıyor.", "%1$@ has used %3$.0f%% CPU for %2$d min."),
        "warn.swap": ("Swap kullanımı yüksek: %@. Mac yavaşlayabilir.", "Swap usage is high: %@. Your Mac may slow down."),
        "warn.title.leak": ("Olası memory leak", "Possible memory leak"),
        "warn.title.runaway": ("Runaway process", "Runaway process"),
        "warn.title.swap": ("Yüksek swap", "High swap"),

        // Log
        "log.title": ("Kayıt", "Log"),
        "log.empty": ("Henüz kayıt yok.", "Nothing logged yet."),
        "log.closed": ("Kapatıldı", "Closed"),
        "log.manual": ("Elle kapatıldı", "Closed by you"),
        "log.would": ("Kapatırdım (deneme)", "Would close (trial)"),
        "log.declined": ("Kapanmayı reddetti", "Declined to quit"),
        "log.warning": ("Uyarı", "Warning"),
        "log.idle.reason": ("%@ boştaydı, %@ kullanıyordu", "idle %@, using %@"),
        "log.declined.reason": ("Muhtemelen kaydedilmemiş belge var. Bugün tekrar denenmeyecek.", "Probably has unsaved work. Won't retry today."),
        "log.clear": ("Temizle", "Clear"),

        // Settings
        "set.title": ("Ayarlar", "Settings"),
        "set.general": ("Genel", "General"),
        "set.language": ("Dil", "Language"),
        "set.lang.system": ("Sistem", "System"),
        "set.design": ("Görünüm", "Design"),
        "set.design.auto": ("Otomatik (Liquid Glass)", "Automatic (Liquid Glass)"),
        "set.design.classic": ("Klasik", "Classic"),
        "set.design.note": ("Liquid Glass macOS 26 ve sonrasında kullanılır.", "Liquid Glass is used on macOS 26 and later."),
        "set.percent.color": ("Yüzdeyi bellek baskısı rengiyle göster", "Color the percentage by memory pressure"),
        "set.percent": ("Menü çubuğunda yüzdeyi göster", "Show percentage in menu bar"),
        "set.login": ("Girişte başlat", "Launch at login"),
        "set.autoclose": ("Otomatik kapatma", "Auto-close"),
        "set.autoclose.on": ("Boşta duran uygulamaları kapat", "Close idle apps"),
        "set.idle": ("Boşta kalma süresi", "Idle time"),
        "set.idle.test": ("%d sn (test)", "%d s (test)"),
        "set.minmem": ("En az bellek (MB)", "Minimum memory (MB)"),
        "set.pressure": ("Sadece memory pressure varken", "Only under memory pressure"),
        "set.trial.end": ("Deneme haftasını şimdi bitir", "End trial week now"),
        "set.trial.left": ("Deneme haftası: %d gün kaldı", "Trial week: %d days left"),
        "set.protect.note": ("Ses çalan, mikrofon kullanan, işlemci kullanan ya da aşağıdaki listede bulunan uygulamalara dokunulmaz. Uygulamalar asla zorla kapatılmaz: kaydedilmemiş belge için \"Kaydet?\" diye sorarsa Hafif geri çekilir ve o gün tekrar denemez.", "Apps playing audio, using the mic, doing work, or on the list below are left alone. Apps are never force-quit: if one asks \"Save changes?\", Hafif backs off and won't retry that day."),
        "set.excluded": ("Asla kapatılmayanlar", "Never closed"),
        "set.excluded.empty": ("Liste boş. Bir uygulama satırının üstüne gelip kilide tıklayarak ekleyebilirsin.", "Empty. Hover an app row and click the lock to add it."),
        "tip.never": ("Asla kapatma", "Never close"),
        "tip.allow": ("Kapatılabilir yap", "Allow closing"),
        "set.alerts": ("Uyarılar", "Alerts"),
        "set.alert.leak": ("Memory leak uyarısı", "Memory leak alerts"),
        "set.alert.runaway": ("Runaway process uyarısı", "Runaway process alerts"),
        "set.alert.swap": ("Yüksek swap uyarısı", "High swap alerts"),
        "set.swap.threshold": ("Swap eşiği (GB)", "Swap threshold (GB)"),
        "set.alert.leak.note": ("Bir uygulamanın belleği 20 dakikadan uzun süre durmadan büyüyorsa (500 MB+) uyarır.", "Alerts when an app's memory keeps growing for 20+ minutes (500 MB+)."),
        "set.alert.runaway.note": ("Bir işlem 3 dakikadan uzun süre %90+ CPU kullanırsa uyarır.", "Alerts when a process uses 90%+ CPU for over 3 minutes."),
        "tip.remove": ("Listeden çıkar", "Remove from list"),
        "set.swap.note": ("Swap, RAM dolunca macOS'un belleği diske yazmasıdır. Bu miktarı geçince uyarır.", "Swap is memory macOS writes to disk when RAM is full. You get an alert above this amount."),

        // About
        "about.text": ("Hafif, her uygulamanın yardımcı işlemleriyle birlikte gerçekte ne kadar bellek kullandığını gösterir ve istersen boşta duranları kibarca kapatır.", "Hafif shows how much memory each app really uses, helpers included, and can politely close the idle ones."),
        "about.version": ("Sürüm %@", "Version %@"),
    ]
}
