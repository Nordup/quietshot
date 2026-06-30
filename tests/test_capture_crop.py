"""Unit tests for region clamping (no portal / display needed)."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "src"))
import capture  # noqa: E402


def test_within_bounds():
    assert capture.clamp_region(1920, 1080, 100, 100, 200, 150) == (100, 100, 200, 150)


def test_overflow_right_bottom():
    # region runs past the edges -> width/height clamped to what's left
    assert capture.clamp_region(1920, 1080, 1900, 1000, 500, 500) == (1900, 1000, 20, 80)


def test_negative_origin():
    assert capture.clamp_region(1920, 1080, -50, -50, 100, 100) == (0, 0, 100, 100)


def test_min_one_pixel():
    cx, cy, cw, ch = capture.clamp_region(1920, 1080, 1919, 1079, 1, 1)
    assert (cx, cy, cw, ch) == (1919, 1079, 1, 1)


def test_origin_at_far_edge_keeps_one_pixel():
    cx, cy, cw, ch = capture.clamp_region(1920, 1080, 5000, 5000, 10, 10)
    assert cw >= 1 and ch >= 1 and cx < 1920 and cy < 1080


if __name__ == "__main__":
    for name, fn in sorted(globals().items()):
        if name.startswith("test_"):
            fn()
            print("ok", name)
    print("capture crop: ALL PASS")
