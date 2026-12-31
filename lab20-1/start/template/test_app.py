import unittest

from app import NAME, answer


class TestAnswer(unittest.TestCase):
    def test_health(self):
        self.assertEqual(answer("/health"), (200, {"status": "ok"}))

    def test_says_its_name(self):
        self.assertEqual(answer("/")[1]["service"], NAME)

    def test_unknown_address(self):
        self.assertEqual(answer("/nothing")[0], 404)
