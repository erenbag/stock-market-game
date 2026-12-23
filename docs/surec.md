# Süreç

Tek geliştirici için hafif bir yöntem: sprint yok, akış var. Bu doküman yalnızca "nasıl çalışırız" sorusuna cevap verir. Ne yapılacağı için bkz. `docs/gereksinimler.md`, nasıl test edildiği için `docs/test-stratejisi.md`, güvenlik kuralları için `docs/guvenlik.md`.

## Yöntem
- **Kanban:** aynı anda en çok 2 iş "Yapılıyor"da. Fazlar GitHub milestone'u olur.
- **Test-önce (TDD):** önce başarısız test, sonra kod. Başarısız test çıktısı (RED kanıtı) görev raporuna girer. Hata düzeltmede önce hatayı yeniden üreten test yazılır. Mevcut doğru kodu koruyan testlerde (ör. özellik testleri) RED kanıtı mutasyonla alınır: korunan kod geçici bozulur, test başarısız olur, kod geri alınır.
- **Kabul ölçütü** Verilen / Olduğunda / O zaman biçiminde yazılır.
- **Kısa ömürlü dal + PR:** her PR'da CI çalışır; PR şablonu Bitti tanımını taşır.

## Hazır tanımı (iş başlamadan önce)
- Kabul ölçütü yazılı.
- Bağımlı karar verilmiş.
- Test yaklaşımı yazılı.
- Boyut tahmini var: S / M / L.

## Bitti tanımı (iş kapanmadan önce)
- Testler önce yazıldı (RED kanıtı raporda).
- CI yeşil, kod incelemesi yapıldı.
- Doküman ve `CHANGELOG.md` güncel, güvenlik maddeleri işaretli; faz kapanışında `README.md` > Roadmap da güncellenir.
- Issue PR'la kapandı (`Closes #N`).

## Kapsam kuralı
Yeni fikir koda girmez; `idea` etiketiyle backlog'a girer. Bir faza alınmasına kullanıcı karar verir. Her faz sonunda backlog birlikte gözden geçirilir: gereksizler kapatılır, borçlar sıraya alınır.

## Sürümleme
- Uygulama ve motor SemVer kullanır (`0.x` ilk yayına kadar). Şema sürümü ayrıdır (`schema_version`).
- `CHANGELOG.md` "Keep a Changelog" biçimindedir.
- Etiketler: `engine-vX.Y.Z`, `app-vX.Y.Z`. 2026-12-16 öncesi sürümler için etiketler geriye dönük eklenir (engine-v0.1.0, app-v0.1.0, engine-v0.2.0).

## Ortamlar
- `dev`: yerel, `--dev --no-encrypt` (komutlar `CLAUDE.md` > Komutlar).
- `prod`: GitHub Actions + Pages.
- Faz 7'de Supabase için ayrı bir `dev` projesi ya da yerel Supabase CLI.
