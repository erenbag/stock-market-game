import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import check_dart_coverage

DOMAIN = "lib/domain/money.dart"
LEDGER = "lib/data/ledger/audit.dart"


def record(path, hit, missed):
    lines = [f"DA:{n},3" for n in range(1, hit + 1)]
    lines += [f"DA:{n},0" for n in range(hit + 1, hit + missed + 1)]
    return "\n".join([f"SF:{path}", *lines, f"LF:{hit + missed}", f"LH:{hit}", "end_of_record", ""])


def make_app(tmp_path, *records, sources=(DOMAIN, LEDGER)):
    for source in sources:
        path = tmp_path / source
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("// code\n", encoding="utf-8")
    (tmp_path / "coverage").mkdir()
    (tmp_path / "coverage" / "lcov.info").write_text("".join(records), encoding="utf-8")
    return tmp_path


def run(app):
    return check_dart_coverage.main(["--app", str(app)])


def test_thresholds():
    assert check_dart_coverage.THRESHOLDS == {"lib/domain/": 96, "lib/data/ledger/": 95}


def test_passes_at_the_thresholds(tmp_path, capsys):
    app = make_app(tmp_path, record(DOMAIN, 96, 4), record(LEDGER, 95, 5))
    assert run(app) == 0
    out = capsys.readouterr().out
    assert "lib/domain/: 96.00% (96/100 lines), at least 96%" in out
    assert "lib/data/ledger/: 95.00% (95/100 lines), at least 95%" in out


@pytest.mark.parametrize(
    ("domain", "ledger", "failed"),
    [((959, 41), (1000, 0), "lib/domain/"), ((1000, 0), (949, 51), "lib/data/ledger/")],
)
def test_each_directory_is_checked_on_its_own(tmp_path, capsys, domain, ledger, failed):
    # both together are far above either threshold
    app = make_app(tmp_path, record(DOMAIN, *domain), record(LEDGER, *ledger))
    assert run(app) == 1
    assert f"{failed} is below its threshold" in capsys.readouterr().err


def test_windows_paths(tmp_path, capsys):
    app = make_app(
        tmp_path, record(r"lib\domain\money.dart", 9, 1), record(r"lib\data\ledger\audit.dart", 10, 0)
    )
    assert run(app) == 1
    assert "lib/domain/: 90.00% (9/10 lines)" in capsys.readouterr().out


def test_absolute_paths(tmp_path):
    app = make_app(tmp_path, record(tmp_path / DOMAIN, 10, 0), record(tmp_path / LEDGER, 10, 0))
    assert run(app) == 0


def test_generated_and_other_files_do_not_count(tmp_path, capsys):
    app = make_app(
        tmp_path,
        record(DOMAIN, 10, 0),
        record(LEDGER, 10, 0),
        record("lib/data/ledger/ledger_database.g.dart", 1, 999),
        record(r"lib\data\ledger\other.g.dart", 1, 999),
        record("lib/data/ledger/ledger_steps.dart", 1, 999),
        record("lib/data/cache.dart", 0, 50),
        record("lib/domain_other/x.dart", 0, 50),
        sources=(DOMAIN, LEDGER, "lib/data/ledger/ledger_database.g.dart"),
    )
    assert run(app) == 0
    assert "lib/data/ledger/: 100.00% (10/10 lines)" in capsys.readouterr().out


def test_two_records_of_one_file_are_merged(tmp_path, capsys):
    app = make_app(
        tmp_path,
        "SF:lib/domain/money.dart\nDA:1,0\nDA:2,1\nend_of_record\n",
        "SF:lib/domain/money.dart\nDA:1,4\nDA:2,0\nend_of_record\n",
        record(LEDGER, 10, 0),
    )
    assert run(app) == 0
    assert "lib/domain/: 100.00% (2/2 lines)" in capsys.readouterr().out


def test_missing_report_is_an_error(tmp_path, capsys):
    assert run(tmp_path) == 2
    assert "flutter test --coverage" in capsys.readouterr().err


@pytest.mark.parametrize(
    "records",
    [
        [],
        [record(DOMAIN, 10, 0)],
        [record(LEDGER, 10, 0)],
        [record(DOMAIN, 10, 0), record("lib/data/ledger/x.g.dart", 10, 0)],
        [record(DOMAIN, 10, 0), record(LEDGER, 0, 0)],
    ],
)
def test_a_directory_without_data_is_an_error(tmp_path, capsys, records):
    app = make_app(tmp_path, *records, sources=())
    assert run(app) == 2
    assert "no coverage data" in capsys.readouterr().err


def test_a_source_file_that_no_test_loads_is_an_error(tmp_path, capsys):
    # the report leaves such a file out, so the percentage would not show it
    app = make_app(
        tmp_path,
        record(DOMAIN, 10, 0),
        record(LEDGER, 10, 0),
        sources=(DOMAIN, LEDGER, "lib/data/ledger/forgotten.dart"),
    )
    assert run(app) == 2
    err = capsys.readouterr().err
    assert "lib/data/ledger/forgotten.dart" in err
    # lcov also leaves out a loaded file that only declares things
    assert "no executable lines" in err


def test_a_damaged_report_is_an_error(tmp_path, capsys):
    app = make_app(tmp_path, record(DOMAIN, 10, 0), "SF:lib/data/ledger/audit.dart\nDA:x\n")
    assert run(app) == 2
    assert "not a coverage report" in capsys.readouterr().err
