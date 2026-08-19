from __future__ import annotations

import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SCHEMA = (ROOT / "sql" / "01_schema.sql").read_text(encoding="utf-8").lower()
ANALYTICS = (ROOT / "sql" / "03_analytics.sql").read_text(encoding="utf-8").lower()


class SqlContractTests(unittest.TestCase):
    def test_required_tables_exist(self) -> None:
        for table in ("companies", "tenders", "lots", "bids", "contractors"):
            with self.subTest(table=table):
                self.assertRegex(SCHEMA, rf"create table if not exists\s+{table}\s*\(")

    def test_foreign_keys_and_indexes_are_present(self) -> None:
        self.assertGreaterEqual(SCHEMA.count("references "), 7)
        self.assertGreaterEqual(SCHEMA.count("create index if not exists"), 7)
        self.assertIn("contractors_winning_bid_fk", SCHEMA)

    def test_business_constraints_are_present(self) -> None:
        for marker in (
            "lots_positive_budget",
            "bids_positive_amount",
            "tenders_deadline_after_publication",
            "unique (lot_id, bidder_company_id)",
        ):
            self.assertIn(marker, SCHEMA)

    def test_two_analytical_queries_are_present(self) -> None:
        statements = [item for item in re.split(r";\s*(?:--[^\n]*\n)*", ANALYTICS) if "select" in item]
        self.assertEqual(len(statements), 2)
        self.assertIn("limit 3", ANALYTICS)
        self.assertIn("savings_percent", ANALYTICS)


if __name__ == "__main__":
    unittest.main()

