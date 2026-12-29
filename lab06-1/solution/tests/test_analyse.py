from pathlib import Path

from analyse import parse_line, summarise

SAMPLE = Path(__file__).parent.parent / "sample.log"
GOOD = ('10.0.0.1 - - [29/Dec/2026:08:10:00 +0100] '
        '"GET /fees?id=7 HTTP/1.1" 200 512')


def test_reads_a_good_line():
    assert parse_line(GOOD) == {
        "address": "10.0.0.1", "hour": "08", "path": "/fees", "status": 200}


def test_a_damaged_line_gives_none():
    assert parse_line("this line is damaged") is None
    assert parse_line("") is None


def test_sample_file():
    report = summarise(SAMPLE.read_text(encoding="utf-8").splitlines())
    assert report["requests"] == 4
    assert report["damaged"] == 1
    assert report["visitors"] == 3
    assert report["server_errors"] == 1
    assert report["error_percent"] == 25.0
    assert report["busiest_hour"] == "08"
    assert report["top_paths"] == [["/fees", 2], ["/", 1], ["/results", 1]]


def test_an_empty_log_is_not_an_error():
    report = summarise([])
    assert report["requests"] == 0
    assert report["error_percent"] == 0.0
