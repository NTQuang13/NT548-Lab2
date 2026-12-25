import unittest

from app import response_for


class OrdersTest(unittest.TestCase):
    def test_orders(self):
        self.assertEqual(response_for("/orders"), (200, {"orders": [{"id": 1, "item": "book"}]}))

    def test_health_and_unknown_path(self):
        self.assertEqual(response_for("/health"), (200, {"status": "ok"}))
        self.assertEqual(response_for("/missing")[0], 404)


if __name__ == "__main__":
    unittest.main()
