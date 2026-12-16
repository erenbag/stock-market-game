# ADR-0007: Cihazda SQLite (drift), çevrimdışı öncelikli

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-15

## Bağlam
Al-sat ve portföy telefonda tutulur; uygulama internetsiz de çalışmalı (FR-17, NFR-03). Para işlemlerinde yarım yazma kabul edilemez (NFR-13). Hesap Faz 7'ye kadar yok (FR-13).

## Karar
Yerel veritabanı SQLite, erişim katmanı drift. Çevrimdışı öncelikli: gerçek kaynak cihazdır, bulut yalnızca yedek ve taşıma (ADR-0008). Her işlem tek atomik işlemdir (transaction). SQLite WAL kipinde ve `synchronous=FULL` ile çalışır. `client_order_id` UNIQUE'tir; yeniden denenen emir ikinci kez uygulanmaz.

## Sonuçlar
- Süreç ortasında kapanma ya da güç kesintisi işlemi yarım bırakmaz; bakiye ve portföy birlikte güncellenir ya da hiç.
- `synchronous=FULL` biraz daha yavaş yazar; işlem sayısı düşük olduğundan kabul edilir.
- Tablolar, kısıtlar ve işlem sınırları `docs/veri-modeli.md`'de; testler Faz 5'te yazılır.
- Cihaz kaybolursa yerel veri gider; hesap bağlanınca bulut yedeği devreye girer (FR-14).

## Değerlendirilen alternatifler
- Sunucu veritabanı birincil: çevrimdışı çalışmaz, ilk sürümde sunucu yok.
- `shared_preferences` / JSON dosyası: işlem ve kısıt yok.
- Hive/Isar: ilişkisel kısıt ve SQL yok.
