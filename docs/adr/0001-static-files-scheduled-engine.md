# ADR-0001: Statik dosya ve zamanlanmış motor (sunucusuz ilk sürüm)

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-15

## Bağlam
`tasarim.md` motoru "Python sunucu (öneri)" diye anar. Tek geliştirici, bütçe sıfır; sürekli açık sunucu bakım ve maliyet yükü getirir. Herkes aynı piyasayı görmeli, fiyat telefonda hesaplanmamalı (FR-01, NFR-06).

## Karar
İlk sürümde sunucu yok. Zamanlanmış GitHub Actions motoru 6 saatte bir çalıştırır, sonraki ~12 saatin fiyatlarını 6 saatlik pencere dosyaları olarak yazar ve statik barındırmaya yükler (FR-19). Uygulama dosyaları indirir ve saate göre oynatır.

## Sonuçlar
- Sıfır işletme maliyeti, sunucu yönetimi yok, herkes aynı dosyayı okur.
- Pencere 12 saat, çalışma 6 saatte bir: bir çalışma gecikse de akış kesilmez (NFR-05).
- Gerçek zamanlı etkileşim (fiyat etkisi, canlı lig) bu yapıda yok; 2. aşamada sunucu gerekebilir. Motor yapısı buna uygun kurulur.
- Actions zamanlaması tam dakikayı garanti etmez; gecikme pencereyle karşılanır.

## Değerlendirilen alternatifler
- Sürekli açık sunucu (VPS/bulut): maliyet ve bakım; ilk sürümde gereksiz.
- Telefonda fiyat üretimi: herkes farklı piyasa görür, hile kolay (tasarım ilkesine aykırı).
