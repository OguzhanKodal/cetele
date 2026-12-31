# Çetele

Günlük hedeflerini, ayırdığın süreyi ve haftalık yapılacaklarını tek bir macOS penceresinde takip et. Haftalar pazartesi başlar. Hedef eklemek için tablodaki **+** düğmesini veya **Görevlerim** kutusundaki alanı kullan. Hedef başlığına sağ tıklayarak ayarlarını ve sırasını değiştirebilir veya hedefi arşivleyebilirsin. **Haftayı PNG kaydet** düğmesi tabloyu ve iki görev kutusunu 2× çözünürlükte kaydeder.

![Çetele](docs/screenshots/light.png)

| Koyu tema | İstatistikler |
|---|---|
| ![Koyu tema](docs/screenshots/dark.png) | ![İstatistikler](docs/screenshots/stats-light.png) |

*Görüntüler örnek veriyle alınmıştır.*

## Kurulum

macOS 14 veya üzeri ve Swift 6 araç zinciri gerekir. Proje klasöründe `./build.sh` çalıştır. Betik `dist/Çetele.app` paketini derler, imzalar ve `~/Applications/` içine kopyalar.

## Google Takvim bağlama

1. macOS’te **Sistem Ayarları → İnternet Hesapları → Google** bölümünden hesabını ekle ve **Takvimler** seçeneğini aç.
2. Çetele’de **Takvimi bağla** düğmesine tıkla ve macOS takvim iznini ver.
3. **Takvimler** düğmesinden haftalık tabloda görmek istediğin takvimleri seç.

Çetele, etkinlikleri macOS Takvim’den salt okunur olarak alır. Takvimlerine etkinlik eklemez, etkinlikleri değiştirmez ve Google hesabına doğrudan bağlanmaz. Bir **Takvimden** önerisine tıkladığında süre yalnızca Çetele’deki hedef kaydına eklenir.

## İstatistikler

Üstteki haftalık süre özetine tıkla veya **⌘I** tuşlarına bas. Haftalık planda bir hedefin **Hafta toplamı** hücresine tıklarsan pencere o hedefe filtrelenir. **Bu hafta**, **Son 4 hafta**, **Son 12 hafta** ve **Tümü** seçenekleriyle süreyi, tamamlanma oranını, serileri ve hedefe ulaşılan günleri inceleyebilirsin. Trend çubuklarının ve ısı haritası hücrelerinin üzerine geldiğinde tarih ve süre ayrıntıları görünür.

Hesaplar haftalık plana kaydedilen süre ve durumları kullanır. Geçmişte kayıt olmayan günler ortalamalara sıfır süreyle katılır. Bugün hesaplara dahildir. Gelecek günler hariç tutulur. Tamamlanma oranında boş ve atlanan hedef-günleri de sayılır. Arşivdeki hedefler, kayıtlarının bulunduğu haftalarda hesaba katılır. Dönem kıyaslaması önceki dönemin aynı sayıda gününü kullanır. Bir hedef seçildiğinde kesikli çizgi günlük grafikte günlük, haftalık grafikte haftalık süre hedefini gösterir. Isı haritası bugüne kadar olan son 12 takvim haftasını kapsar.

**İstatistikleri PNG kaydet**, seçili aralık ve hedefle tüm raporu açık görünümde 2× çözünürlükte kaydeder. Kayıt penceresi Masaüstü’nü önerir.

## Veri ve sayaç

Veriler `~/Library/Application Support/Cetele/data.json` dosyasına otomatik kaydedilir. Uygulamanın eski adı Haftalık Plan'dı; ilk açılışta `HaftalikPlan/data.json` varsa buraya kopyalanır, eskisi silinmez. Menü çubuğundaki saat simgesinden veya **Görevlerim** kutusundaki oynat düğmesinden sayaç başlatabilirsin. **Mini sayaç** diğer pencerelerin üzerinde durur ve konumunu hatırlar. **Durdur ve kaydet**, geçen süreyi en yakın dakikaya yuvarlayarak bugünün hücresine ekler. Kaydedilen en kısa süre bir dakikadır. Çalışan sayaç, uygulama kapalıyken de süreyi sayar.

## Kısayollar

| Kısayol | İşlem |
| --- | --- |
| ⌘← / ⌘→ | Önceki veya sonraki hafta |
| ⌘T | Bu haftaya dön |
| ⌘E | Haftayı açık görünümde 2× PNG olarak kaydet |
| ⌘I | İstatistikleri aç |
| ⌘M | Mini sayacı göster veya gizle |

Hedefin işaretine tıklayarak durumunu değiştir, kutunun geri kalanına tıklayarak süreyi ve notu düzenle.

## Uygulama simgesi ve test verisi

Simgeyi yeniden oluşturmak için `swift scripts/generate-icon.swift` çalıştır. Betik `Resources/AppIcon.icns` dosyasını üretir, `build.sh` dosyayı uygulama paketine ekler.

`CETELE_DATA=/yol/test.json` ortam değişkeni uygulamayı ayrı bir veri dosyasıyla başlatır. Bu değişken ayarlıyken, uygulamanın çalıştırılabilir dosyasına `--snapshot /yol/gorsel.png --appearance light|dark` vererek pencere görseli alınabilir. Farklı bir haftayı görüntülemek için `--date YYYY-MM-DD` eklenebilir. Mini sayaç için `--mini`, haftalık PNG çıktısını denemek için `--export` eklenebilir.

`CETELE_MOCK_EVENTS=/yol/etkinlikler.json` sistem takvimi yerine örnek etkinlikleri okur. JSON, `title`, `start`, `end`, `allDay`, `calendarTitle`, `colorHex`, `id` ve isteğe bağlı `sourceTitle` alanlarına sahip etkinliklerden oluşan bir listedir. Tarihler ISO 8601 biçimindedir. `--snapshot` ile birlikte `--calendar-settings` takvim seçim panelinin görselini üretir.

Takvim kontrollerini eski veri dosyasının bir test kopyasıyla çalıştırmak için `CETELE_DATA=/yol/eski-veri-kopyasi.json ./scripts/check-calendar.sh` kullan.

İstatistik hesaplarını denetlemek için `./scripts/check-stats.sh` çalıştır. İstatistik görseli almak için örnek veriyle `--snapshot /yol/istatistik.png --statistics week|fourWeeks|twelveWeeks|all` kullan. Tek hedef için `--statistics-goal "Spor"`, 2× PNG dışa aktarımını denemek için `--export` ekle.

## Lisans

[MIT](LICENSE)

[Powered by Nüve Dijital](https://nuvedigital.com)
