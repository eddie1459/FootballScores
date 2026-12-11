import unittest

from api.crowd_scores import resolve_crowd_scores


class CrowdScoreResolutionTests(unittest.TestCase):
    def test_single_submission_accepted(self) -> None:
        r = resolve_crowd_scores([(21, 14)])
        self.assertEqual(r.state, "accepted")
        self.assertEqual((r.away_score, r.home_score), (21, 14))

    def test_matching_pair_accepted(self) -> None:
        r = resolve_crowd_scores([(7, 3), (7, 3)])
        self.assertEqual(r.state, "accepted")
        self.assertEqual(r.agreement_count, 2)

    def test_conflicting_scores(self) -> None:
        r = resolve_crowd_scores([(7, 3), (6, 3)])
        self.assertEqual(r.state, "conflict")
        self.assertIsNone(r.away_score)

    def test_majority_wins(self) -> None:
        r = resolve_crowd_scores([(14, 7), (14, 7), (10, 7)])
        self.assertEqual(r.state, "accepted")
        self.assertEqual((r.away_score, r.home_score), (14, 7))
        self.assertEqual(r.agreement_count, 2)


if __name__ == "__main__":
    unittest.main()