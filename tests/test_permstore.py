"""Smoke test for the permission-store wrapper. Does not modify any grants;
just verifies the read path is well-formed (returns a dict, never raises) both
with and without a live session bus."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "src"))
import permstore  # noqa: E402


def test_lookup_returns_dict():
    result = permstore.lookup()
    assert isinstance(result, dict)


def test_seed_is_noop_for_empty_input():
    # seed([]) must not raise and must change nothing.
    assert permstore.seed([]) == []


if __name__ == "__main__":
    for name, fn in sorted(globals().items()):
        if name.startswith("test_"):
            fn()
            print("ok", name)
    print("permstore: ALL PASS")
