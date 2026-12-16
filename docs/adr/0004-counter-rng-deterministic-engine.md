# ADR-0004: Sayaç tabanlı RNG ve deterministik motor

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-15

## Bağlam
Motor tohumlu olmalı, aynı girdi aynı çıktıyı vermeli, motor 6 saatlik parçalarla çalışsa da tek seferlik çalışmayla aynı sonuç çıkmalı (NFR-06, FR-18). Yeni şirket eklemek diğerlerinin fiyatını değiştirmemeli (FR-01). İşletim sisteminden bağımsız tekrarlanabilirlik gerekir.

## Karar
Rastgelelik, tohum ve bağlamdan (şirket, zaman adımı, amaç) türetilen anahtarlı blake2b sayaç tabanlı bir üreteçten gelir (`engine/market_engine/rng.py`). Gizli akış yoktur: her rastgele değer yalnızca anahtarının fonksiyonudur. Fiyat modeli kesin Ornstein-Uhlenbeck çözümüdür. Altın test çıktıyı sabitler.

## Sonuçlar
- Bölünmüş ve tek seferlik ilerleme aynı sonucu verir; bir şirket eklemek ya da çıkarmak diğerlerini etkilemez.
- Sayısal bir değişiklik altın testi kırar; bilerek güncellenmeden geçemez.
- Çapraz işletim sistemi doğrulaması ayrı iş (#11).
- Her değer ayrı anahtarla hesaplandığı için hız, sıralı üreteçten düşüktür; 20 şirket ölçeğinde sorun değil.

## Değerlendirilen alternatifler
- `random.Random` / NumPy üreteci: akış sırasına bağlı; parçalı çalışma ve şirket ekleme sonucu değiştirir, sürüm farkı riski.
- Durumda üreteç konumu saklamak: sürekli durum, bölme invariantı kırılgan.
