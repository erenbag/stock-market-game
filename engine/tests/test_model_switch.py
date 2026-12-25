"""Rehearsal of the switch to the new news model: state, commands, drill and guards.

The switch time is injected by the tests; LIVE_SCHEDULE itself stays as it is in the code.
"""

import gzip
import json
import shutil
from datetime import datetime, timedelta
from pathlib import Path

import pytest
from test_fetch import KEY, LAUNCH_ISO, SEED, SIGN_KEY, run
from test_simulator_v2 import M3, START, ScriptedRng, _item, _sim

from market_engine import news_v2
from market_engine.cli import main
from market_engine.news_v2 import MODELS, NewsModel, events_of_hour
from market_engine.publish import (
    PublicData,
    PublishError,
    advance_published,
    generate_windows,
    read_previous,
    write_outputs,
)
from market_engine.rng import Rng
from market_engine.simulator import initial_market_state
from market_engine.state import encrypt, key_from_text, load_state, state_to_bytes
from market_engine.universe import build_universe

HOUR = 3_600_000
DAY = 24 * HOUR
WINDOW = 6 * HOUR
LAUNCH = 1_798_761_600_000  # 2027-01-01T00:00Z
SWITCH = LAUNCH + 24 * HOUR  # 2027-01-02T00:00Z
LATER = LAUNCH + 42 * HOUR  # ahead of every state and publication below
STATE_KEY = key_from_text(KEY)
U = build_universe()
HEADING = "Model geçişi ve geri dönüş"
RUNBOOK = Path(__file__).resolve().parents[2] / "docs" / "runbook.md"


@pytest.fixture
def live(monkeypatch):
    """Sets the schedule the code is released with."""

    def use(*rows):
        monkeypatch.setattr(news_v2, "LIVE_SCHEDULE", tuple(rows))

    use()
    return use


class Runs:
    """A market after genesis (k = 0, state at +12 h) and after each advance (+6 h each)."""

    def __init__(self, base, *schedule, advances=4):
        self.base = base
        with pytest.MonkeyPatch.context() as m:
            m.setattr(news_v2, "LIVE_SCHEDULE", ())
            assert run(base / "run", "genesis") == 0
            self._keep(0)
            m.setattr(news_v2, "LIVE_SCHEDULE", schedule)
            for k in range(1, advances + 1):
                assert run(base / "run", "advance", "--now", at(k)) == 0
                self._keep(k)

    def _keep(self, k):
        shutil.copytree(self.base / "run", self.base / str(k))

    def state(self, k):
        return self.base / str(k) / "state.bin"

    def out(self, k):
        return self.base / str(k) / "out"


def at(k):
    """The moment of advance k; it produces up to +12 h + k windows."""
    return (datetime.fromisoformat(LAUNCH_ISO) + timedelta(hours=6 * k)).isoformat()


@pytest.fixture(scope="module")
def old(tmp_path_factory):
    """Produced without a switch: today's code, or an old commit started again."""
    return Runs(tmp_path_factory.mktemp("old"))


@pytest.fixture(scope="module")
def new(tmp_path_factory):
    """Released before the switch and advanced across it. State times: 12, 18, 24, 30, 36 h."""
    return Runs(tmp_path_factory.mktemp("new"), (2, SWITCH))


@pytest.fixture
def place(tmp_path):
    """A working directory with a state and a publication from different moments."""

    def put(state, out):
        base = tmp_path / "work"
        shutil.copytree(out, base / "out")
        shutil.copy(state, base / "state.bin")
        return base

    return put


def snapshot(base):
    return {p.relative_to(base).as_posix(): p.read_bytes() for p in base.rglob("*") if p.is_file()}


def advance(base, k):
    return run(base, "advance", "--now", at(k))


def drill(state, site, head=None):
    argv = ["drill", "--state", str(state), "--site", str(site)]
    argv += [] if head is None else ["--head-state", str(head)]
    return main(argv, env={"MARKET_SEED": SEED, "STATE_KEY": KEY})


def models(state):
    return load_state(state, STATE_KEY).news_models


def as_v2(state, target):
    """The same state as the code before version 3 wrote it, encrypted with the test key."""
    saved = load_state(state, STATE_KEY)
    assert saved.news_models == ()
    doc = json.loads(state_to_bytes(saved.state, saved.seed_fingerprint, ()))
    del doc["news_models"]
    doc["version"] = 2
    raw = json.dumps(doc, sort_keys=True, separators=(",", ":")).encode()
    target.write_bytes(encrypt(raw, STATE_KEY))
    return target


SECRETS = (SEED, KEY, SIGN_KEY, "confirmed", "denied", "rumor", "effect", "strength", "log_")


def refused(capsys, base, call, code):
    """The command ends with ``code``, changes no file and tells nothing secret."""
    before = snapshot(base)
    capsys.readouterr()
    assert call() == code
    said = capsys.readouterr()
    assert snapshot(base) == before
    assert not [s for s in SECRETS if s in said.out + said.err]
    return said.err


# --- The planned switch ------------------------------------------------------------------


def test_the_switch_is_recorded_once_it_is_passed(new):
    assert [models(new.state(k)) for k in range(5)] == [
        (), (), (), ((2, SWITCH),), ((2, SWITCH),)
    ]
    assert load_state(new.state(2), STATE_KEY).state.t_ms == SWITCH


def test_prices_differ_from_the_old_model_only_after_the_switch(new, old):
    a, b = snapshot(new.out(4) / "ticks"), snapshot(old.out(4) / "ticks")
    names = [f"{LAUNCH + i * WINDOW}.json.gz" for i in range(6)]
    assert sorted(a) == sorted(b) == names
    assert [a[n] == b[n] for n in names] == [True, True, True, True, False, False]
    first, first_old = (json.loads(gzip.decompress(x[names[4]]))["prices"] for x in (a, b))
    assert {c: p[0] for c, p in first.items()} == {c: p[0] for c, p in first_old.items()}
    assert {c: p[1] for c, p in first.items()} != {c: p[1] for c, p in first_old.items()}


def test_one_run_across_the_switch_equals_four(new, place, live):
    live((2, SWITCH))
    base = place(new.state(0), new.out(0))
    assert advance(base, 4) == 0
    assert snapshot(base / "out") == snapshot(new.out(4))
    assert models(base / "state.bin") == ((2, SWITCH),)


@pytest.mark.parametrize("rows", [(), ((2, LATER),), ((2, LAUNCH),)])
def test_a_recorded_switch_wins_over_the_code(new, place, live, rows):
    live(*rows)
    base = place(new.state(3), new.out(3))
    assert advance(base, 4) == 0
    assert snapshot(base / "out") == snapshot(new.out(4))
    assert models(base / "state.bin") == ((2, SWITCH),)


def test_no_secret_in_the_files_across_the_switch(new):
    files = snapshot(new.out(4))
    opened = b"".join(gzip.decompress(d) if n.endswith(".gz") else d for n, d in files.items())
    assert not [w for w in (b"effect", b"surprise", b"news_models", b"accuracy") if w in opened]
    keys = {"id", "time_ms", "kind", "template_id", "company_id", "sector_id", "params"}
    for row in json.loads(files["news.json"]):
        assert set(row) - {"follow_up_of"} == keys


# --- A restored older state --------------------------------------------------------------


@pytest.mark.parametrize("k", [0, 2])
def test_a_state_from_before_the_switch_restores_the_market(new, place, live, tmp_path, k):
    live((2, SWITCH))
    base = place(as_v2(new.state(k), tmp_path / "backup.bin"), new.out(4))
    assert advance(base, 4) == 0
    assert snapshot(base / "out") == snapshot(new.out(4))
    assert models(base / "state.bin") == ((2, SWITCH),)


@pytest.mark.parametrize(("k", "head"), [(0, 4), (1, 2), (2, 4), (3, 4)])
def test_drill_is_green_on_every_side_of_the_switch(new, live, tmp_path, k, head):
    live((2, SWITCH))
    state = new.state(k) if k == 3 else as_v2(new.state(k), tmp_path / "backup.bin")
    assert drill(state, new.out(4), new.state(head)) == 0


def test_drill_before_the_first_run_of_this_version(old, live, tmp_path):
    a = as_v2(old.state(0), tmp_path / "a.bin")
    b = as_v2(old.state(1), tmp_path / "b.bin")
    assert drill(a, old.out(1), b) == 0


@pytest.mark.parametrize("with_head", [True, False])
def test_drill_with_a_wrong_switch_time_exits_5(new, live, capsys, with_head):
    live((2, SWITCH + WINDOW))
    head = new.state(4) if with_head else None
    err = refused(capsys, new.base, lambda: drill(new.state(1), new.out(4), head), 5)
    assert ("HEAD state" in err) == with_head


# --- Guards ------------------------------------------------------------------------------


def test_state_past_the_switch_without_a_record_exits_3(old, place, live, capsys):
    # An old commit was started again, or the switch time was set too early.
    live((2, SWITCH))
    base = place(old.state(3), old.out(3))
    err = refused(capsys, base, lambda: advance(base, 4), 3)
    assert "2027-01-02T06:00:00Z" in err and "2027-01-02T00:00:00Z" in err
    assert HEADING in err
    assert HEADING in RUNBOOK.read_text(encoding="utf-8")


def test_drill_refuses_states_past_the_switch_without_a_record(old, live, capsys):
    live((2, SWITCH))
    site = old.out(4)
    for state, head in ((3, None), (1, 4)):
        head = None if head is None else old.state(head)
        err = refused(capsys, old.base, lambda s=state, h=head: drill(old.state(s), site, h), 3)
        assert HEADING in err


@pytest.mark.parametrize("k", [1, 2])
def test_publication_of_an_old_commit_past_the_switch_exits_3(old, place, live, capsys, k):
    # The old commit deployed, but its state was not saved.
    live((2, SWITCH))
    base = place(old.state(k), old.out(4))
    err = refused(capsys, base, lambda: advance(base, 4), 3)
    assert str(SWITCH) in err and HEADING in err


@pytest.mark.parametrize("k", [1, 4])
def test_a_later_switch_time_recovers_from_an_old_commit(old, place, live, k):
    live((2, LATER))
    base = place(old.state(k), old.out(4))
    published = snapshot(base / "out" / "ticks")
    assert advance(base, 6) == 0
    ticks = snapshot(base / "out" / "ticks")
    assert {n: ticks[n] for n in published} == published
    assert models(base / "state.bin") == ((2, LATER),)
    assert drill(old.state(3), base / "out", base / "state.bin") == 0


@pytest.mark.parametrize("offset", [HOUR, 10_000, 1])
def test_switch_inside_a_window_exits_2(new, place, live, capsys, offset):
    live((2, LATER + offset))
    base = place(new.state(1), new.out(1))
    refused(capsys, base, lambda: advance(base, 2), 2)
    refused(capsys, base, lambda: drill(new.state(0), new.out(1)), 2)
    fresh = base / "fresh"
    refused(capsys, base, lambda: run(fresh, "genesis"), 2)


def test_unusable_schedules_stop_before_writing(new, place, live, capsys, monkeypatch):
    monkeypatch.setitem(MODELS, 3, M3)
    base = place(new.state(1), new.out(1))
    for rows, code in (
        (((9, LATER),), 3),
        (((2, LATER), (2, LATER + WINDOW)), 2),
        (((2, LATER), (3, LATER)), 2),
        (((3, LATER), (2, LATER + WINDOW)), 2),
    ):
        live(*rows)
        refused(capsys, base, lambda: advance(base, 2), code)


LAST = LAUNCH + 5 * WINDOW  # the published window after the state of advance 3


def _edit_tick(out, change):
    path = out / "ticks" / f"{LAST}.json.gz"
    doc = json.loads(gzip.decompress(path.read_bytes()))
    path.write_bytes(change(doc))


def test_published_prices_that_would_change_exit_3(new, place, live, capsys):
    live((2, SWITCH))
    base = place(new.state(3), new.out(4))

    def raise_one(doc):
        doc["prices"]["BLKS"][2159] += 1
        return gzip.compress(json.dumps(doc).encode())

    _edit_tick(base / "out", raise_one)
    err = refused(capsys, base, lambda: advance(base, 4), 3)
    assert str(LAST) in err


def test_a_time_before_the_last_publication_exits_2(new, place, live, capsys):
    # It would keep candles the publication has dropped, and a later restore would stop falsely.
    live((2, SWITCH))
    base = place(new.state(3), new.out(4))
    err = refused(capsys, base, lambda: advance(base, 3), 2)
    assert "--now" in err
    assert "2027-01-01T18:00:00Z" in err and "2027-01-02T00:00:00Z" in err


def test_the_clock_may_be_before_the_launch(old, place, live, monkeypatch):
    # Genesis dates its publication to a launch that may still be hours away (runbook 14); the
    # first scheduled runs come before it.
    base = place(old.state(0), old.out(0))
    monkeypatch.setattr("market_engine.cli.time.time_ns", lambda: (LAUNCH - 3 * HOUR) * 10**6)
    assert run(base, "advance") == 0
    manifest = json.loads((base / "out" / "manifest.json").read_bytes())
    assert manifest["generated_at_ms"] == LAUNCH - 3 * HOUR


def test_an_unreadable_published_window_exits_3(new, place, live, capsys):
    live((2, SWITCH))
    base = place(new.state(3), new.out(4))
    _edit_tick(base / "out", lambda _: b"no gzip")
    refused(capsys, base, lambda: advance(base, 4), 3)


def test_the_same_prices_in_another_compression_are_accepted(new, place, live):
    live((2, SWITCH))
    base = place(new.state(3), new.out(4))
    _edit_tick(base / "out", lambda doc: gzip.compress(json.dumps(doc, indent=1).encode(), 1))
    assert advance(base, 4) == 0
    assert snapshot(base / "out") == snapshot(new.out(4))


@pytest.mark.parametrize("edit", ["missing", "added", "changed"])
def test_published_news_that_would_change_exits_3(new, place, live, capsys, edit):
    live((2, SWITCH))
    base = place(new.state(3), new.out(4))
    path = base / "out" / "news.json"
    rows = json.loads(path.read_bytes())
    i = next(i for i, r in enumerate(rows) if r["time_ms"] > LAST)
    if edit == "missing":
        del rows[i]
    elif edit == "added":
        rows.insert(i + 1, rows[i] | {"id": rows[i]["id"] + "-x"})
    else:
        rows[i] = rows[i] | {"template_id": "x"}
    path.write_text(json.dumps(rows), encoding="utf-8")
    err = refused(capsys, base, lambda: advance(base, 4), 3)
    assert "news" in err


def test_news_older_than_the_published_list_is_no_difference(tmp_path):
    # A backup 31 days old: the publication has dropped the news of its first day.
    sim = _sim(())
    start = LAUNCH - 31 * DAY
    data = PublicData()
    first = initial_market_state(U, start)
    _, windows = generate_windows(sim, first, LAUNCH, HOUR, data)
    count = len(data.news)
    write_outputs(tmp_path, U, data, windows, LAUNCH, 3600)
    prev = read_previous(tmp_path)
    assert len(prev.data.news) < count
    state, _ = advance_published(sim, first, LAUNCH + WINDOW, HOUR, prev, tmp_path)
    assert state.t_ms == LAUNCH + WINDOW


def test_a_shorter_run_keeps_the_later_news(new, place, live):
    live((2, SWITCH))
    for k in (0, 4):
        prev = read_previous(new.out(4))
        news = list(prev.data.news)
        state = load_state(new.state(k), STATE_KEY).state
        sim = _sim(((MODELS[2], SWITCH),), rng=Rng(SEED.encode()))
        advance_published(sim, state, LAUNCH + 3 * WINDOW, 10_000, prev, new.out(4))
        assert prev.data.news == news


def test_two_follow_ups_with_one_id_are_no_difference(tmp_path):
    # Two rumors settle at the same moment: both count, one row is published.
    draws = (
        _item("DRSU", START, kind_u=0.9, slot=60)
        | _item("DRSU", START + HOUR, kind_u=0.9, slot=60, strength_u=0.0)
        | {("n2-resolve|DRSU", START, 0): 0.0, ("n2-resolve|DRSU", START, 1): 0.5}
        | {("n2-resolve|DRSU", START + HOUR, 0): 0.0,
           ("n2-resolve|DRSU", START + HOUR, 1): 0.360530}
    )
    sim = _sim(((MODELS[2], START),), rng=ScriptedRng(draws))
    first = initial_market_state(U, START)
    data = PublicData()
    _, windows = generate_windows(sim, first, START + WINDOW, 60_000, data)
    assert [n["kind"] for n in data.news] == ["rumor", "rumor", "rumor_confirmed"]
    write_outputs(tmp_path, U, data, windows, START, 60)
    prev = read_previous(tmp_path)
    advance_published(sim, first, START + WINDOW, 60_000, prev, tmp_path)
    prev.data.news[-1]["follow_up_of"] = "x"
    with pytest.raises(PublishError, match="news"):
        advance_published(sim, first, START + WINDOW, 60_000, prev, tmp_path)


# --- Every published file ----------------------------------------------------------------

BACKUP = START + DAY  # Tuesday 00:00, three hours into a market day
END = START + 5 * DAY


@pytest.fixture(scope="module")
def week(tmp_path_factory):
    """An old state and a publication four days ahead of it, in hourly steps.

    In between: earnings, dividends and fund NAVs; windows and 1m candles that left the site.
    """
    sim = _sim(())
    data = PublicData()
    first = initial_market_state(U, START)
    backup, early = generate_windows(sim, first, BACKUP, HOUR, data)
    _, late = generate_windows(sim, backup, END, HOUR, data)
    out = tmp_path_factory.mktemp("week") / "out"
    write_outputs(out, U, data, early + late, END - 12 * HOUR, 3600)
    return backup, out


@pytest.fixture
def again(week, tmp_path):
    """Makes the days after the backup again, on top of an edited copy of the publication."""
    out = tmp_path / "out"
    shutil.copytree(week[1], out)

    def call(name=None, edit=None, until=END + WINDOW):
        if name is not None:
            path = out / name
            raw = path.read_bytes()
            zipped = name.endswith(".gz")
            doc = json.loads(gzip.decompress(raw) if zipped else raw)
            edit(doc)
            raw = json.dumps(doc).encode()
            path.write_bytes(gzip.compress(raw) if zipped else raw)
        prev = read_previous(out)
        before = snapshot(out)
        try:
            state, windows = advance_published(_sim(()), week[0], until, HOUR, prev, out)
        finally:
            assert snapshot(out) == before
        return prev, state, windows

    call.out = out
    return call


def _after_backup(rows, key):
    return next(r for r in rows if r[key] > BACKUP)


def _change(rows, key, field):
    _after_backup(rows, key)[field] += 1


def _drop(rows, key):
    rows.remove(_after_backup(rows, key))


def _add(rows, key):
    rows.append(rows[-1] | {key: rows[-1][key] + 1})


@pytest.mark.parametrize(("name", "word", "edit"), [
    ("corporate.json", "earnings",
     lambda d: _change(d["earnings"], "time_ms", "net_income_kurus")),
    ("corporate.json", "earnings", lambda d: _drop(d["earnings"], "time_ms")),
    ("corporate.json", "earnings", lambda d: _add(d["earnings"], "time_ms")),
    ("corporate.json", "dividends",
     lambda d: _change(d["dividends"], "announce_ms", "amount_per_share_kurus")),
    ("corporate.json", "dividends", lambda d: _drop(d["dividends"], "announce_ms")),
    ("corporate.json", "dividends", lambda d: _add(d["dividends"], "ex_ms")),
    ("funds.json", "funds", lambda d: _change(next(iter(d.values())), 0, 1)),
    ("funds.json", "funds", lambda d: _drop(next(iter(d.values())), 0)),
    ("candles/1m.json.gz", "1m candles", lambda d: _change(d["BLKS"], 0, 2)),
    ("candles/1h.json.gz", "1h candles", lambda d: _change(d["BLKS"], 0, 2)),
    ("candles/1h.json.gz", "1h candles", lambda d: _drop(d["BLKS"], 0)),
    ("candles/1d.json.gz", "1d candles", lambda d: _change(d["BLKS"], 0, 1)),
    ("candles/1d.json.gz", "1d candles", lambda d: _change(d["BLKS"], 0, 4)),
])
def test_published_rows_that_would_change_are_refused(again, name, word, edit):
    with pytest.raises(PublishError, match=f"the {word} made again") as error:
        again(name, edit)
    assert HEADING in str(error.value)


@pytest.mark.parametrize("field", [2, 3, 4])
def test_the_day_of_the_backup_is_checked_as_far_as_it_is_made_again(again, field):
    # Its open came before the backup; its high, low and close must fit the hours after it.
    def edit(doc):
        rows = [r for r in doc["BLKS"] if r[0] == BACKUP - 3 * HOUR]
        rows[0][field] = 1 if field == 2 else 10**9

    with pytest.raises(PublishError, match="1d candles"):
        again("candles/1d.json.gz", edit)


def test_the_unchanged_publication_is_no_difference(again):
    prev, state, windows = again()
    files = snapshot(again.out)
    manifest = json.loads(files["manifest.json"])
    # The cases that could give a false alarm are really there.
    assert manifest["windows"][0]["start_ms"] > BACKUP  # windows that left the site
    minutes = json.loads(gzip.decompress(files["candles/1m.json.gz"]))["BLKS"]
    assert minutes[0][0] > BACKUP  # trimmed candles
    assert prev.data.candles_1d["BLKS"][-1].t_ms + DAY > END  # a day still open at the end
    assert state.t_ms == END + WINDOW
    assert [w.start_ms for w in windows] == list(range(BACKUP, END + WINDOW, WINDOW))
    # ... and the result is that of a run from the newest state.
    whole = PublicData()
    generate_windows(_sim(()), initial_market_state(U, START), END + WINDOW, HOUR, whole)
    whole.trim(END)
    prev.data.trim(END)
    assert prev.data == whole


def test_a_repeated_run_changes_nothing(again):
    published = read_previous(again.out).data
    prev, state, _ = again(until=END)
    assert prev.data == published
    assert state.t_ms == END


def test_a_shorter_run_goes_on_to_the_published_end(again):
    # Stopping earlier would give the open daily candle an older close.
    published = read_previous(again.out).data
    prev, state, _ = again(until=BACKUP + WINDOW)
    assert prev.data == published
    assert state.t_ms == END


def test_a_run_aimed_before_the_state_makes_nothing(again):
    # The publication is ahead of the state here, but the run asks for less than the state has.
    published = read_previous(again.out).data
    prev, state, windows = again(until=BACKUP)
    assert (state.t_ms, windows) == (BACKUP, [])
    assert prev.data == published


def test_dividends_older_than_400_days_are_no_difference(week):
    backup, out = week
    prev = read_previous(out)
    announced = sorted({d["announce_ms"] for d in prev.data.dividends if d["ex_ms"] > BACKUP})
    assert len(announced) > 1
    # The publication is just old enough to have dropped the first of them.
    generated_at = announced[0] + 400 * DAY
    prev.data.trim(generated_at)
    assert announced[0] not in {d["announce_ms"] for d in prev.data.dividends}
    prev.manifest["generated_at_ms"] = generated_at
    state, _ = advance_published(_sim(()), backup, END, HOUR, prev, out)
    assert state.t_ms == END


def test_a_changed_name_is_no_difference(again):
    again("universe.json", lambda d: d["companies"][0].update(name="Yeni Ad"))


def test_an_old_dividend_of_zero_is_no_difference(again):
    # Published by the code before #47, which today's code does not make again.
    again("corporate.json", lambda d: d["dividends"].append(
        d["dividends"][-1] | {"company_id": "BLKS", "amount_per_share_kurus": 0}))


@pytest.mark.parametrize("start", [END - WINDOW, END - 7 * WINDOW])
def test_a_listed_window_that_is_missing_is_refused(again, start):
    (again.out / "ticks" / f"{start}.json.gz").unlink()
    with pytest.raises(PublishError, match=str(start)):
        again()


def test_a_missing_window_exits_3(new, place, live, capsys):
    live((2, SWITCH))
    for k in (3, 4):  # ahead of the state, and behind it
        shutil.rmtree(tmp := place(new.state(k), new.out(4)) / "out" / "ticks")
        tmp.mkdir()
        base = tmp.parents[1]
        refused(capsys, base, lambda b=base: advance(b, 4), 3)
        shutil.rmtree(base)


# --- A second switch ---------------------------------------------------------------------


@pytest.fixture
def leaky(monkeypatch):
    """Two versions with a leak before nearly every item, twelve items a day per company."""
    monkeypatch.setitem(MODELS, 2, NewsModel(2, company_news_per_day=12, leak_probability=1.0))
    monkeypatch.setitem(MODELS, 3, M3)


def test_a_second_switch_needs_a_margin_to_the_published_end(old, place, live, leaky, capsys):
    live((2, LAUNCH + 2 * WINDOW))
    base = place(old.state(0), old.out(0))
    assert advance(base, 1) == 0
    behind = (base / "state.bin").read_bytes()  # state at 18 h
    assert advance(base, 2) == 0  # published up to 24 h
    ahead = (base / "state.bin").read_bytes()
    (base / "state.bin").write_bytes(behind)
    # The new switch is six hours after the state, but right at the published end.
    live((2, LAUNCH + 2 * WINDOW), (3, SWITCH))
    refused(capsys, base, lambda: advance(base, 3), 3)
    live((2, LAUNCH + 2 * WINDOW), (3, SWITCH + WINDOW))
    assert advance(base, 4) == 0
    assert models(base / "state.bin") == ((2, LAUNCH + 2 * WINDOW), (3, SWITCH + WINDOW))
    assert ahead != behind


# --- Genesis -----------------------------------------------------------------------------


def test_genesis_records_the_start_of_the_history(tmp_path, live, new):
    live((2, SWITCH))
    start = LAUNCH - 2 * DAY
    assert run(tmp_path, "genesis") == 0
    assert models(tmp_path / "state.bin") == ((2, start),)
    news = json.loads((tmp_path / "out" / "news.json").read_bytes())
    assert [n for n in news if n["kind"] == "rumor_denied"]
    # A switch at time 0 would have published answers to rumors nobody could read.
    orphans = {
        e.id
        for h in range(start - DAY - HOUR, start, HOUR)
        for e in events_of_hour(U, Rng(SEED.encode()), h, MODELS[2], 0).news
        if e.follow_up_of and start < e.time_ms and int(e.follow_up_of.split("-")[0]) <= start
    }
    assert orphans
    assert not orphans & {n["id"] for n in news}
    ids = {n["id"] for n in news}
    assert {n["follow_up_of"] for n in news if "follow_up_of" in n} <= ids

    before = (tmp_path / "state.bin").read_bytes()
    shutil.copytree(tmp_path / "out", tmp_path / "copy")
    assert advance(tmp_path, 3) == 0  # across the switch time of the code
    with_row = snapshot(tmp_path / "out")
    assert models(tmp_path / "state.bin") == ((2, start),)
    shutil.rmtree(tmp_path / "out")
    (tmp_path / "copy").rename(tmp_path / "out")
    (tmp_path / "state.bin").write_bytes(before)
    live()
    assert advance(tmp_path, 3) == 0
    assert snapshot(tmp_path / "out") == with_row


def test_genesis_without_a_schedule_stays_on_the_old_model(old):
    assert models(old.state(0)) == ()


def test_genesis_takes_the_newest_version(tmp_path, live, monkeypatch):
    monkeypatch.setitem(MODELS, 3, M3)
    live((2, LAUNCH - DAY), (3, LATER))
    assert run(tmp_path, "genesis") == 0
    assert models(tmp_path / "state.bin") == ((3, LAUNCH - 2 * DAY),)
