import unittest

from app import response_for


class CatalogTest(unittest.TestCase):
    def test_items(self):
        self.assertEqual(response_for("/items"), (200, {"items": ["book", "pen"]}))

    def test_health_and_unknown_path(self):
        self.assertEqual(response_for("/health"), (200, {"status": "ok"}))
        self.assertEqual(response_for("/missing")[0], 404)


if __name__ == "__main__":
    unittest.main()
