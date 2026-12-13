<p align="center">
  <img src="docs/icon.png" width="128" alt="Hafif icon">
</p>

<h1 align="center">Hafif</h1>

<p align="center">
  A tiny macOS menu bar app that shows how much memory each app <i>really</i> uses,<br>
  and can politely close the ones you forgot about.
</p>

<p align="center">
  <a href="#türkçe">Türkçe</a> · <a href="#english">English</a>
</p>

<p align="center">
  <img src="docs/overview.png" width="300" alt="Overview">
  &nbsp;&nbsp;
  <img src="docs/settings.png" width="300" alt="Settings">
</p>

---

## Türkçe

Hafif, menü çubuğunda yaşayan küçük bir bellek yöneticisi. Her uygulamanın yardımcı işlemleriyle birlikte gerçekte ne kadar RAM kullandığını gösterir. İstersen uzun süredir boşta duran uygulamaları kibarca kapatır.

### Özellikler

- **Gerçek bellek kullanımı:** Chrome sekmeleri, Safari WebContent, Electron yardımcıları gibi alt işlemler sahibi olan uygulamanın satırında toplanır.
- **Sistem ve arka plan:** Kernel (wired), Compressed bellek ve arka plan işlemleri ayrı bir bölümde gösterilir. Bunlar sadece bilgi içindir, kapatılamaz.
- **Uyarılar** (sadece bildirim gönderir, hiçbir şeyi kapatmaz):
  - **Memory leak:** 20 dakikadan uzun süre durmadan 500 MB+ büyüyen uygulama.
  - **Runaway process:** 3 dakikadan uzun süre %90+ CPU kullanan işlem.
  - **Yüksek swap:** RAM dolunca diske yazılan bellek, belirlediğin eşiği geçince.
- **Kibar otomatik kapatma:** Varsayılan olarak **1 saat** boyunca kullanılmayan uygulamalar (Ayarlar'dan 15 dakika ile 8 saat arası seçilebilir) ⌘Q ile kapatılır gibi kapatılır, asla zorla kapatılmaz. "Kaydet?" diye soran uygulamadan Hafif geri çekilir ve o gün tekrar denemez.
- **Dokunulmayanlar:**
  - Öndeki uygulama.
  - Ses çalan ya da mikrofon kullanan uygulamalar.
  - İşlemciyi kullanan, yani çalışan uygulamalar.
  - Terminaller, Finder, toplantı uygulamaları ve senin "Asla kapatma" listen.
- **Deneme haftası:** İlk 7 gün hiçbir şeyi kapatmaz, sadece neyi kapatacağını Kayıt'a yazar.
- **İki görünüm:** macOS 26 ve sonrasında Liquid Glass, öncesinde klasik görünüm.
- **Türkçe ve İngilizce arayüz.**
- **Hafif:** ~2 MB indirme, boştayken ~20 MB RAM ve %0 CPU.

### Kurulum

1. [Releases](../../releases) sayfasından `Hafif.zip` dosyasını indir ve aç.
2. `Hafif.app`'i **Uygulamalar** klasörüne sürükle.
3. Uygulama imzasız olduğu için ilk açılışta macOS uyarı verir. *Sistem Ayarları → Gizlilik ve Güvenlik* sayfasının en altındaki **Yine de Aç** düğmesine bas.

Gereksinim: macOS 14 (Sonoma) veya üstü.

### Kaynaktan derleme

```bash
git clone https://github.com/MMertDincer/Hafif.git
cd Hafif
./build.sh            # dist/Hafif.app
./build.sh release    # universal (Apple Silicon + Intel) dist/Hafif.zip
swift test            # birim testleri
```

Xcode 16 veya üstü gerekir.

### Nasıl çalışır?

- **Uygulama başına bellek:** Etkinlik Monitörü'ndeki "Bellek" sütunuyla aynı değer olan `phys_footprint` okunur.
- **Yardımcı işlemlerin gruplanması:** Her işlem sırasıyla şu yollarla sahibi olan uygulamaya bağlanır: macOS'un "sorumlu işlem" bilgisi, ebeveyn zinciri ve uygulama paketinin yolu.
- **Toplam kullanım:** Etkinlik Monitörü'ndeki "Kullanılan Bellek" ile aynı şekilde hesaplanır: uygulama belleği + wired + compressed.
- **Boşta kalma süresi:** Bir uygulamanın en son öne geldiği andan itibaren sayılır.

---

## English

Hafif is a small memory manager that lives in your menu bar. It shows how much RAM each app really uses, helper processes included, and can politely close apps that have been sitting idle for a long time.

### Features

- **Real memory per app:** Chrome tabs, Safari WebContent, Electron helpers and other child processes are counted under the app that owns them.
- **System & background:** Kernel (wired), compressed memory and background processes get their own section. It is informational only and can't be closed.
- **Alerts** (notifications only, nothing is closed):
  - **Memory leak:** an app that keeps growing by 500 MB+ for over 20 minutes.
  - **Runaway process:** a process using 90%+ CPU for over 3 minutes.
  - **High swap:** memory written to disk when RAM is full goes above your threshold.
- **Polite auto-close:** Apps unused for **1 hour** by default (adjustable from 15 minutes to 8 hours in Settings) are quit the normal way, like ⌘Q, and never force-quit. If an app asks "Save changes?", Hafif backs off and doesn't retry that day.
- **Never touched:**
  - The frontmost app.
  - Apps playing audio or using the microphone.
  - Apps busy with work, i.e. using the CPU.
  - Terminals, Finder, meeting apps and your own "Never close" list.
- **Trial week:** For the first 7 days nothing is closed. Hafif only logs what it *would* have closed.
- **Two designs:** Liquid Glass on macOS 26+, a classic look on earlier versions.
- **Turkish and English UI.**
- **Lightweight:** ~2 MB download, ~20 MB RAM and 0% CPU when idle.

### Install

1. Download `Hafif.zip` from [Releases](../../releases) and unzip it.
2. Drag `Hafif.app` into **Applications**.
3. The app is not notarized, so macOS warns on first launch. Click **Open Anyway** at the bottom of *System Settings → Privacy & Security*.

Requires macOS 14 (Sonoma) or later.

### Build from source

```bash
git clone https://github.com/MMertDincer/Hafif.git
cd Hafif
./build.sh            # dist/Hafif.app
./build.sh release    # universal (Apple Silicon + Intel) dist/Hafif.zip
swift test            # unit tests
```

Requires Xcode 16 or later.

### How it works

- **Memory per app:** Hafif reads `phys_footprint`, the same number as Activity Monitor's "Memory" column.
- **Grouping helpers:** Each process is matched to its owning app using, in order, macOS's "responsible process" info, the parent chain and the app bundle path.
- **Total usage:** Calculated the same way as Activity Monitor's "Memory Used": app memory + wired + compressed.
- **Idle time:** Counted from the moment an app was last in front.

---

## License

[MIT](LICENSE)
