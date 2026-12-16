# ADR-0005: Para tam sayı kuruş, fon payı tam sayı mikro-pay

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-15

## Bağlam
Para kayan noktayla tutulursa yuvarlama hataları birikir; ödenen ve beklenen tutar tutmaz (NFR-13). Hisse fiyatı en çok 2 ondalıktır; fonlarda kesirli pay vardır (FR-06, `plan.md` Kararlar #7).

## Karar
- Para tam sayı kuruştur, en çok 2 ondalık. Kuruş altı sonuçlar yarım yukarı yuvarlanır. Komisyon = tutar × 1/1000 (0,421 TL → 0,42; 0,425 → 0,43).
- Fon payı tam sayı mikro-paydır (10⁻⁶). Alınan pay = `tutar_kuruş × 10⁴ × 10⁶ / nav_e4`, aşağı yuvarlanır (NAV 4 ondalıklı tam sayı).
- Aynı kurallar Python motorunda ve Dart uygulamasında, aynı test vektörleriyle uygulanır.

## Sonuçlar
- Toplamlar tam tutar; yinelemeli işlemde sapma olmaz.
- İki dilde aynı yuvarlama için ortak test vektörleri gerekir (Faz 5, `docs/test-stratejisi.md`).
- Pay aşağı yuvarlandığı için kullanıcı hiçbir zaman ödediğinden fazla değer almaz; kalan kuruş altı fark tutarsızlık değil, kuraldır.
- Dart `int` 64 bit; çarpımlar bu sınırda kalmalı, taşma testi yazılır.

## Değerlendirilen alternatifler
- `double`/`float`: biriken yuvarlama hatası.
- Ondalık kitaplık (`Decimal`): her yerde ek bağımlılık, yavaş; tamsayı yeter.
