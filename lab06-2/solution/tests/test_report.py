from register_report.report import find_problems

TODAY = "2026-12-29"


def server(**changes):
    normal = {"name": "web-01", "environment": "test",
              "owner": "ada", "last_backup": "2026-12-28"}
    return {**normal, **changes}


def test_a_healthy_server_has_no_problem():
    assert find_problems([server()], TODAY, 7) == []


def test_a_server_without_an_owner():
    assert find_problems([server(owner=None)], TODAY, 7) == [
        {"server": "web-01", "problem": "no owner"}]


def test_a_backup_exactly_at_the_limit_is_accepted():
    assert find_problems([server(last_backup="2026-12-22")], TODAY, 7) == []
    assert len(find_problems([server(last_backup="2026-12-21")], TODAY, 7)) == 1


def test_a_server_can_have_two_problems():
    bad = server(owner=None, last_backup=None)
    assert [p["problem"] for p in find_problems([bad], TODAY, 7)] == [
        "never backed up", "no owner"]
