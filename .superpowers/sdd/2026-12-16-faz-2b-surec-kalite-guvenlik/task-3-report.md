# Task 3 report (review fixes)
Commit 1 0eb16f9: docs/gereksinimler.md created (19 FR, 14 NFR, traceability, open questions).
Commit 2 "docs: tighten requirements per review", all in docs/gereksinimler.md:
1. FR-04: insufficient-cash rejection is now decided; old open question 6 removed.
2. FR-07: entitlement = quantity held at the ex time, paid to cash at that time (no separate pay date); missed-while-closed criterion reworded.
3. FR-19: cron `17 */6 * * *`; alarm when manifest generated_at_ms is older than 8 h (plan 3.1/3.4).
4. FR-10: 0.65-0.75 over >=1000 signals, plan 2.5, test_news.py::test_signal_accuracy cited.
5. FR-06: source cites Kararlar #7.
6. NFR-14: Firebase removed; Supabase with link to adr/0008; old open question 12 removed.
7. FR-05: caveat linking open question (now 9) on closures longer than the published window.
Open questions renumbered: 12 -> 10.
Earlier verified: minSdk = flutter.minSdkVersion = 24 (FlutterExtension.kt).
