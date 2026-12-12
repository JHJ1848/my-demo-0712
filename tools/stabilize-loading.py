"""Run from the repo root against isolated media copies. Does not publish files."""

import csv
import subprocess
import imageio_ffmpeg
import cv2 as cv
import numpy as np
from pathlib import Path
from scipy.ndimage import gaussian_filter1d, median_filter

cv.setNumThreads(3)
work = Path("output/town-stabilize-1212")
# Reference rectangles in the 640 x 360 contact sheet. Track at full resolution.
background_boxes = {
    "left": [4, 22, 61, 159],
    "shed": [74, 79, 148, 134],
    "cart": [33, 207, 154, 284],
    "house": [368, 34, 501, 170],
    "right": [584, 21, 637, 153],
    "stack": [469, 175, 620, 221],
    "table": [388, 268, 528, 338],
}


def track(path):
    cap = cv.VideoCapture(str(path))
    slices = {}
    pts = []
    out = []
    for i in range(190):
        ok, f = cap.read()
        assert ok
        g = cv.cvtColor(f, cv.COLOR_BGR2GRAY)
        if i == 0:
            ref = g
            for k, (x, y, u, v) in background_boxes.items():
                p = cv.goodFeaturesToTrack(
                    ref[y * 3 : v * 3, x * 3 : u * 3],
                    maxCorners=55,
                    qualityLevel=0.02,
                    minDistance=12,
                    blockSize=7,
                )
                slices[k] = slice(len(pts), len(pts) + len(p))
                pts.extend(p.reshape(-1, 2) + np.float32([x * 3, y * 3]))
            p0 = np.float32(pts)
        p1, ok, e = cv.calcOpticalFlowPyrLK(
            ref,
            g,
            p0,
            None,
            winSize=(25, 25),
            maxLevel=2,
            criteria=(cv.TERM_CRITERIA_EPS | cv.TERM_CRITERIA_COUNT, 20, 0.01),
        )
        d = p1 - p0
        d[(ok[:, 0] == 0) | (e[:, 0] > 20)] = np.nan
        out.append(d)
    cap.release()
    tracks = np.stack(out)
    return np.stack(
        [np.nanmedian(tracks[:, s], axis=1) for s in slices.values()], axis=1
    )


def correct(tracks):
    # Give each of the seven background regions one vote. No person, moving paper or logo in fit.
    background = np.median(tracks, axis=1)
    # Reject one-frame jumps from the smooth trajectory, including at the very end.
    baseline = median_filter(background, size=(5, 1), mode="reflect")
    smooth = gaussian_filter1d(baseline, 4, axis=0)
    # The foreground moves slightly less than the perimeter. Avoid locking the frame to the outer edges.
    return 0.87 * (smooth - background)


def encode(source, output, offsets):
    # The upstream video and the game both use 4:2:0. Translate the native planes once.
    ff = [imageio_ffmpeg.get_ffmpeg_exe(), "-nostdin", "-loglevel", "error"]
    raw = ["-f", "rawvideo", "-pix_fmt", "yuv420p"]
    read = ff + ["-i", str(source), "-an", *raw, "pipe:1"]
    write = ff + [
        "-y",
        *raw,
        "-s",
        "1920x1080",
        "-r",
        "24",
        "-i",
        "pipe:0",
        "-an",
        "-c:v",
        "libtheora",
        "-q:v",
        "8",
        "-pix_fmt",
        "yuv420p",
        str(output),
    ]
    with subprocess.Popen(read, stdout=subprocess.PIPE) as decoder, subprocess.Popen(
        write, stdin=subprocess.PIPE
    ) as encoder:
        for dx, dy in offsets:
            for sample in [1, 2, 2]:
                w, h = 1920 // sample, 1080 // sample
                plane = np.frombuffer(decoder.stdout.read(w * h), np.uint8).reshape(
                    h, w
                )
                transform = np.float32([[1, 0, dx / sample], [0, 1, dy / sample]])
                result = cv.warpAffine(
                    plane,
                    transform,
                    (w, h),
                    flags=cv.INTER_LANCZOS4,
                    borderMode=cv.BORDER_REPLICATE,
                )
                encoder.stdin.write(result.tobytes())
        assert not decoder.stdout.read(1)
        encoder.stdin.close()
        if decoder.wait() or encoder.wait():
            raise RuntimeError("Video conversion failed")


if __name__ == "__main__":
    tracks = track(work / "upstream.mp4")
    offsets = correct(tracks)
    assert np.isfinite(offsets).all() and abs(offsets).max() < 2.5
    with (work / "corrections.csv").open("w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["frame_0_based", "shift_x_px", "shift_y_px"])
        for i, (x, y) in enumerate(offsets):
            w.writerow([i, round(float(x), 5), round(float(y), 5)])
    encode(work / "upstream.mp4", work / "candidate.ogv", offsets)
