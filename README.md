# borsa-oyunu (temporary name)

A portrait mobile game that teaches how stock markets work by trading in a **fully fictional** market.
No real money, no real companies, no real market data, no investment advice.

> The game name is temporary. It lives in one place: [`config/game.json`](config/game.json).

## Repository layout

| Folder | What |
| --- | --- |
| `engine/` | Python price engine: seeded, deterministic; produces price/news files |
| `app/` | Flutter (Dart) mobile app: downloads the files and shows them by clock |
| `config/` | Shared settings (game name, starting cash, commission, ...) |
| `docs/` | Design document (`tasarim.md`, Turkish) and plan (`plan.md`) |

## How it works (first release)

1. A scheduled GitHub Actions workflow runs the engine a few times a day.
2. The engine writes the next 12 hours of prices and news as static files and publishes them to free static hosting.
3. The app downloads the files and plays them back according to the current time. All prices are computed by the engine, never on the phone.

## Status

Planning. See [`docs/plan.md`](docs/plan.md).

## License

[MIT](LICENSE)
