# ADR-0009: Kanban, TDD ve kısa ömürlü dallar

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-16

## Bağlam
Tek geliştirici, faz faz teslim, her fazda denenebilir çıktı. Sprint törenleri anlamsız; ama iş sınırı ve kalite kapısı gerekli. Hesap verebilirlik kod incelemesi ve testle sağlanır (NFR-06, NFR-13).

## Karar
Kanban akışı (aynı anda en çok 2 iş), test-önce geliştirme ([`surec.md`](../surec.md)), kısa ömürlü dal ve PR (CI yeşil olmadan birleşmez). Kurallar ve tanımlar `docs/surec.md`'dedir; bu ADR yalnızca neden öyle olduğunu kaydeder.

## Sonuçlar
- Az tören, düşük yük; tek kişilik ekip için yeterli.
- Test-önce, motorda (141 test, altın test) zaten işledi; uygulamada kural aynen sürer.
- Disiplin sözle değil araçla: dal koruması, CI kapsama eşiği, PR şablonu. Uygulayıcısız kural yazılmaz.
- Uzun ömürlü dal yok: faz dalları faz sonunda birleşir, ara işler kısa PR'dır.

## Değerlendirilen alternatifler
- Scrum (sprint, tören): tek kişide gereksiz.
- Test-sonra: motorun deterministik invariantları ancak önce yazılan testle güvence altına alınır.
- Doğrudan `main`'e commit: CI kapısı yok.
