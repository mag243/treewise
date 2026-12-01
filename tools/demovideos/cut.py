"""Cuts the demo videos' scenes out of XCTest's screen recordings (ADR 0158).

Each scene's test attaches a mark named like demovideo-explorer-light: when the test
and the scene started and ended and its window's frame. Its recording is the test's
screen recording. The scene becomes explorer-light.mp4, explorer-light.gif and
explorer-light.png, its first frame, for a poster.

XCTest's recording waits as long as the test does between two steps. The cut drops the
frames that hardly differ from the one before (ffmpeg's mpdecimate) and shortens each
still moment to at most STILL_LIMIT, which keeps the video brisk while each step still
shows, and rests at the end before the loop starts again.

Usage: python3 -I cut.py <attachments> <output folder>
The attachments folder holds a folder of each scene's exported attachments, each with
its manifest.json.
"""

import json
import subprocess
import sys
from pathlib import Path

MARK_PREFIX = "demovideo-"
RECORDING_PREFIX = "Screen Recording"
# The longest a still moment lasts in the video, and the rest before the loop restarts.
STILL_LIMIT = 0.6
# How different a frame must be to count as a change, in mpdecimate's units: enough
# for a moving pointer, so a drag stays smooth.
CHANGE = "hi=768:lo=320:frac=0.1"
LOOP_REST = 1.5
# The site's video: as wide as the window's content, at a frame rate that keeps it small.
VIDEO_WIDTH = 1280
VIDEO_FPS = 30
VIDEO_QUALITY = "26"  # x264's constant rate factor: higher is smaller.
# The README's GIF: narrower and fewer frames, as a GIF is large.
GIF_WIDTH = 800
GIF_FPS = 12


def ffmpeg(*arguments: str) -> None:
    subprocess.run(["ffmpeg", "-v", "error", "-y", *arguments], check=True)


def video_width(recording: Path) -> int:
    """The recording's width in pixels."""
    output = subprocess.run(
        ["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
         "stream=width", "-of", "csv=p=0", str(recording)],
        check=True, capture_output=True, text=True,
    ).stdout
    return int(output.strip())


def crop_filter(mark: dict, scale: float) -> str:
    """The ffmpeg crop of the scene's window, in the recording's pixels, even-sized."""
    x, y, width, height = (round(value * scale) for value in mark["frame"])
    return f"crop={width // 2 * 2}:{height // 2 * 2}:{x}:{y}"


def cut(mark: dict, recording: Path, output: Path) -> None:
    """Writes the scene's MP4, GIF and poster."""
    start = mark["start"] - mark["testStart"]
    end = mark["end"] - mark["testStart"]
    scale = video_width(recording) / mark["screenWidth"]
    # Each frame that changes follows the one before after its own wait, but at most
    # STILL_LIMIT.
    shorten = (
        f"mpdecimate={CHANGE},"
        "setpts='if(eq(N,0),0,PREV_OUTPTS+min(PTS-PREV_INPTS,"
        f"{STILL_LIMIT}/TB))'"
    )
    name = output / mark["scene"]
    ffmpeg(
        "-ss", f"{start:.3f}", "-to", f"{end:.3f}", "-i", str(recording), "-an",
        "-vf", f"{crop_filter(mark, scale)},{shorten},fps={VIDEO_FPS},"
        f"scale={VIDEO_WIDTH}:-2:flags=lanczos,"
        f"tpad=stop_mode=clone:stop_duration={LOOP_REST}",
        "-c:v", "libx264", "-preset", "slow", "-crf", VIDEO_QUALITY,
        "-pix_fmt", "yuv420p", "-movflags", "+faststart", f"{name}.mp4",
    )
    ffmpeg(
        "-i", f"{name}.mp4",
        "-vf", f"fps={GIF_FPS},scale={GIF_WIDTH}:-1:flags=lanczos,split[a][b];"
        "[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4",
        f"{name}.gif",
    )
    ffmpeg("-i", f"{name}.mp4", "-frames:v", "1", f"{name}.png")
    sizes = ", ".join(
        f"{suffix} {Path(f'{name}.{suffix}').stat().st_size // 1024} KB"
        for suffix in ("mp4", "gif")
    )
    print(f"    {mark['scene']}: {duration(Path(f'{name}.mp4')):.1f} s, {sizes}")


def duration(video: Path) -> float:
    output = subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0",
         str(video)],
        check=True, capture_output=True, text=True,
    ).stdout
    return float(output.strip())


def scenes(manifest: Path) -> list:
    """Each scene's mark with its test's screen recording, from one manifest."""
    found = []
    for test in json.loads(manifest.read_text()):
        mark, recording = None, None
        for attachment in test.get("attachments", []):
            name = attachment.get("suggestedHumanReadableName", "")
            path = manifest.parent / attachment["exportedFileName"]
            if name.startswith(MARK_PREFIX):
                mark = json.loads(path.read_text())
            elif name.startswith(RECORDING_PREFIX):
                recording = path
        if mark and recording:
            found.append((mark, recording))
        elif mark:
            sys.exit(f"No screen recording of {mark['scene']}: run with the demo scheme.")
    return found


def main() -> None:
    exported, output = Path(sys.argv[1]), Path(sys.argv[2])
    count = 0
    for manifest in sorted(exported.glob("*/manifest.json")):
        for mark, recording in scenes(manifest):
            cut(mark, recording, output)
            count += 1
    if count == 0:
        sys.exit("No scenes in the result bundles.")


if __name__ == "__main__":
    main()
