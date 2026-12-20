"""Offline tests only. No subprocess, database or network required."""
from io import BytesIO
from tempfile import TemporaryDirectory
from unittest import TestCase, main
from unittest.mock import patch
import logical as job


class Checks(TestCase):
    def test_cutoff(self):
        output = BytesIO()
        with self.assertRaises(ValueError):
            job.bounded_copy(BytesIO(b"123"), output, 2)
        self.assertLessEqual(output.tell(), 2)
        job.bounded_copy(BytesIO(b"123"), output, 3)
        self.assertEqual(output.getvalue(), b"123")

    def test_bad_inventory(self):
        for rows in [None, [{"name": "a", "size": -1}], [{"name": "a", "size": True}]]:
            with self.assertRaises(ValueError):
                job.inventory(rows)

    def run_job(self, occupancy, data, fail=False):
        remote = {}
        def fake_dump(path, recipient, limit):
            path.write_bytes(data)
        def fake_put(action, *args):
            self.assertEqual(action, "put")
            self.assertIn("--no-overwrite", args)
            self.assertIn("--no-multipart", args)
            key = args[args.index("--name") + 1]
            self.assertTrue(key.startswith("logical/"))
            remote[key] = len(data)
        with TemporaryDirectory() as folder, patch.object(job, "dump", fake_dump), \
                patch.object(job, "listing", side_effect=[{}, {"old": occupancy}, remote]), \
                patch.object(job, "oci", fake_put):
            def execute():
                job.backup(folder, "age1" + "a"*58, 4, 8)
            if fail:
                with self.assertRaises(ValueError):
                    execute()
                self.assertFalse(remote)
            else:
                execute()
                self.assertTrue(remote)

    def test_exact_budget(self):
        self.run_job(4, b"1234")

    def test_remote_race(self):
        self.run_job(5, b"1234", True)

    def test_bad_local_size(self):
        self.run_job(0, b"", True)
        self.run_job(0, b"12345", True)


if __name__ == "__main__":
    main()
