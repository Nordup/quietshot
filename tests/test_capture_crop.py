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


def test_multihead_promotes_side_by_side_primary():
    # primary 1920x1080 at origin on a 3840x1080 desktop -> capture everything
    assert capture.wants_full_desktop(0, 0, 1920, 1080, 3840, 1080) is True


def test_multihead_promotes_stacked_primary():
    # stacked monitors: primary is full-width but shorter than the 1920x2160 desktop
    assert capture.wants_full_desktop(0, 0, 1920, 1080, 1920, 2160) is True


def test_multihead_ignores_zoom_region():
    assert capture.wants_full_desktop(100, 100, 400, 300, 3840, 1080) is False


def test_multihead_ignores_non_origin_monitor():
    # explicitly targeting the right-hand monitor -> not promoted (keeps click offset)
    assert capture.wants_full_desktop(1920, 0, 1920, 1080, 3840, 1080) is False


def test_multihead_single_monitor_is_noop():
    # one monitor: the request already is the whole desktop -> nothing to promote
    assert capture.wants_full_desktop(0, 0, 1920, 1080, 1920, 1080) is False


if __name__ == "__main__":
    for name, fn in sorted(globals().items()):
        if name.startswith("test_"):
            fn()
            print("ok", name)
    print("capture crop: ALL PASS")
